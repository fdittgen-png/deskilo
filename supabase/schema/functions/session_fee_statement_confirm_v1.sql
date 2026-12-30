-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_fee_statement_confirm_v1(p_workspace_id uuid, p_statement_id uuid, p_revision integer, p_request_id uuid, p_leave_open boolean DEFAULT false, p_accept_difference_minor bigint DEFAULT NULL::bigint, p_replace_rejected boolean DEFAULT false)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid := public.session_fee_actor(p_workspace_id);
  v_digest text := md5(concat_ws('|', v_me, p_statement_id, p_revision, p_leave_open, coalesce(p_accept_difference_minor::text, '-'), p_replace_rejected));
  v_done jsonb;
  t public.session_fee_statements;
  d public.purchase_documents;
  v_total bigint;
  v_open int;
  v_difference bigint;
  v_make boolean;
begin
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'fee_confirm', v_digest);
  if v_done is not null then return v_done; end if;
  perform public.session_fee_lock(p_workspace_id);
  t := public.session_fee_statement_hold(p_workspace_id, p_statement_id);
  select * into d from public.purchase_documents x where x.id = t.document_id for update;
  v_make := public.session_fee_on_confirm(p_workspace_id, t.supplier_id) = 'generate';
  if t.state = 'confirmed' then
    if p_replace_rejected and v_make and d.state in ('rejected', 'cancelled') then
      update public.session_fee_statements x
         set document_id = public.session_fee_document_make(t), document_origin = 'generated', invoice_id = null,
             accepted_difference_minor = null, revision = x.revision + 1
       where x.id = t.id;
    end if;
    return public.purchase_request_end(p_workspace_id, p_request_id, 'fee_confirm', v_digest, public.session_fee_answer(t.id, 'done'));
  end if;
  if t.revision is distinct from p_revision then
    raise exception 'the statement changed since it was read' using errcode = 'DK409', detail = jsonb_build_object('revision', t.revision)::text;
  end if;
  if t.period_end > public.workspace_today(p_workspace_id) then
    perform public.refuse('DKO18', jsonb_build_object('reason', 'period_running', 'period_end', t.period_end), 'the period is not over');
  end if;
  -- a session closed or a rule set since the lines were read: refused, and the lines stay as they were read
  if public.session_fee_refresh(t.id) then
    raise exception 'the sessions changed since the statement was proposed' using errcode = 'DK409',
          detail = jsonb_build_object('revision', t.revision, 'reason', 'lines_changed')::text;
  end if;
  select count(*)::int into v_open from public.session_fee_sessions(t) f where f.settle is not null;
  if v_open > 0 and not coalesce(p_leave_open, false) then
    perform public.refuse('DKO18', jsonb_build_object('reason', 'to_settle', 'count', v_open), 'sessions of this statement are still to settle');
  end if;
  v_total := public.session_fee_total(t.id);
  if v_total < 0 then
    perform public.refuse('DKO18', jsonb_build_object('reason', 'negative_total', 'total_minor', v_total),
      'a statement does not claim money back: that is a credit note of the supplier, or stays for a later statement');
  end if;
  if d.id is not null then
    if d.state in ('rejected', 'cancelled') or d.supplier_id is distinct from t.supplier_id or d.currency <> t.currency then
      perform public.refuse('DKO18', '{"reason": "invoice_not_live"}'::jsonb, 'the linked invoice is no longer one of this supplier: link another');
    end if;
    v_difference := (public.session_fee_bill(d.id) ->> 'gross_minor')::bigint - v_total;
    if v_difference <> 0 and v_difference is distinct from t.accepted_difference_minor and v_difference is distinct from p_accept_difference_minor then
      -- nothing was done, so the request is not kept: the same one may come again with the decision
      return public.session_fee_answer(t.id, 'difference');
    end if;
  elsif v_make and v_total > 0 then
    d.id := public.session_fee_document_make(t);
    t.document_origin := 'generated';
  end if;
  update public.session_fee_lines l set member_id = p.member_id, owner_known = p.had_account
    from public.session_practitioners p where l.statement_id = t.id and p.id = l.practitioner_id;
  update public.session_fee_statements x
     set state = 'confirmed', confirmed_at = public.business_now(p_workspace_id), confirmed_by = v_me, document_id = d.id, document_origin = t.document_origin,
         accepted_difference_minor = nullif(v_difference, 0), revision = x.revision + 1
   where x.id = t.id;
  return public.purchase_request_end(p_workspace_id, p_request_id, 'fee_confirm', v_digest, public.session_fee_answer(t.id, 'done'));
end;
$function$
