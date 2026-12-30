-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.release_purchase_hold_v1(p_workspace_id uuid, p_obligation_id uuid, p_revision integer, p_reason text, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_digest text;
  v_done jsonb;
  o public.purchase_obligations;
  d public.purchase_documents;
  v_result jsonb;
  v_rule text;
  v_gross bigint;
begin
  v_me := public.command_actor(p_workspace_id, 'approveExpenses', 'purchases',
    'releasing a held payable is not available', 'releasing a held payable is not available');
  if p_request_id is null then
    perform public.refuse('DKX11', '{"problem": "request"}'::jsonb, 'a release has its request id');
  end if;
  if btrim(coalesce(p_reason, '')) = '' then
    perform public.refuse('DKX11', '{"problem": "reason"}'::jsonb, 'state why the held payable is released');
  end if;
  v_digest := md5(v_me::text || p_obligation_id::text || coalesce(p_revision, 0)::text || btrim(p_reason));
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'release_hold', v_digest);
  if v_done is not null then return v_done; end if;

  perform pg_advisory_xact_lock(hashtext(p_workspace_id::text));
  select * into o from public.purchase_obligations
   where id = p_obligation_id and workspace_id = p_workspace_id for update;
  if o.id is null then
    perform public.refuse('DKX11', '{"problem": "unknown"}'::jsonb, 'unknown payable');
  end if;
  if o.state <> 'held' then
    perform public.refuse('DKD01', jsonb_build_object('state', o.state), 'this payable is not held');
  end if;
  if o.revision <> coalesce(p_revision, 0) then
    raise exception 'stale revision' using errcode = 'DK409', detail = jsonb_build_object('revision', o.revision)::text;
  end if;
  -- four eyes, as decide_purchase_v1: whoever captured or sent the bill releases it only below the amount the business
  -- allows, or while nobody else may
  select * into d from public.purchase_documents where id = o.purchase_id and workspace_id = p_workspace_id;
  if d.submitter_member_id = v_me or d.submitted_by_member_id = v_me then
    select coalesce(sum(l.gross_cents), 0)::bigint into v_gross from public.purchase_lines l where l.purchase_id = d.id;
    v_rule := public.may_decide_own(p_workspace_id, 'approveExpenses', v_me, public.purchase_amount_functional(d.id, v_gross, v_me));
    if v_rule is null then
      perform public.refuse_own_decision(p_workspace_id, 'approveExpenses', v_me,
        'another person releases a bill you submitted');
    end if;
  end if;
  update public.purchase_obligations
     set state = 'open', release_reason = left(btrim(p_reason), 300), released_by_member_id = v_me,
         released_at = public.business_now(p_workspace_id), revision = revision + 1
   where id = o.id;
  if v_rule in ('sole', 'test_side') then
    perform public.record_sole_decision(p_workspace_id, v_me, 'hold_released', v_gross, d.currency, d.id);
  end if;
  select jsonb_build_object('obligation', public.purchase_obligation_json(po)) into v_result
    from public.purchase_obligations po where po.id = o.id;
  return public.purchase_request_end(p_workspace_id, p_request_id, 'release_hold', v_digest, v_result);
end;
$function$
