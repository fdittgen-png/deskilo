-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_fee_statement_line_v1(p_workspace_id uuid, p_statement_id uuid, p_revision integer, p_request_id uuid, p_line jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid := public.session_fee_actor(p_workspace_id);
  v_digest text := md5(concat_ws('|', v_me, p_statement_id, p_revision, p_line));
  v_done jsonb;
  t public.session_fee_statements;
  c public.session_fee_lines;
  v_label text := btrim(p_line ->> 'label');
  v_amount bigint;
  v_teacher uuid := nullif(p_line ->> 'practitioner_id', '')::uuid;
  v_teachers uuid[];
  v_worth bigint;
  v_replaced boolean;
begin
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'fee_line', v_digest);
  if v_done is not null then return v_done; end if;
  perform public.session_fee_lock(p_workspace_id);
  t := public.session_fee_statement_hold(p_workspace_id, p_statement_id);
  if t.state <> 'proposed' then
    perform public.refuse('DKO18', '{"reason": "statement_confirmed"}'::jsonb, 'a confirmed statement is not changed');
  end if;
  if t.revision is distinct from p_revision then
    raise exception 'the statement changed since it was read' using errcode = 'DK409', detail = jsonb_build_object('revision', t.revision)::text;
  end if;
  if (p_line ->> 'remove')::boolean then
    delete from public.session_fee_lines l where l.statement_id = t.id and l.id = (p_line ->> 'id')::uuid and l.kind <> 'session';
    if not found then
      perform public.refuse('DKO18', '{"reason": "line_unknown"}'::jsonb, 'no such adjustment or correction on this statement');
    end if;
  else
    if coalesce(char_length(v_label), 0) not between 1 and 120 then
      perform public.refuse('DKO18', '{"reason": "label"}'::jsonb, 'an adjustment and a correction say what they are for');
    end if;
    if p_line ->> 'kind' = 'correction' then
      v_amount := case when p_line ->> 'fee_minor' ~ '^[0-9]{1,9}$' then (p_line ->> 'fee_minor')::bigint end;
      if v_amount is null then
        perform public.refuse('DKO18', '{"reason": "amount"}'::jsonb, 'a session is paid an amount of zero or more');
      end if;
      select l.* into c from public.session_fee_lines l join public.session_fee_statements x on x.id = l.statement_id
       where l.workspace_id = p_workspace_id and l.id = (p_line ->> 'corrects_line_id')::uuid and l.kind = 'session'
         and x.state = 'confirmed' and x.supplier_id = t.supplier_id;
      if c.id is null then
        perform public.refuse('DKO18', '{"reason": "line_unknown"}'::jsonb, 'a correction names a confirmed session of this supplier');
      end if;
      if exists (select 1 from public.session_fee_lines l join public.session_fee_statements x on x.id = l.statement_id
                  where l.corrects_line_id = c.id and x.state = 'proposed' and x.id <> t.id) then
        perform public.refuse('DKO18', '{"reason": "corrected_elsewhere"}'::jsonb, 'another proposed statement corrects this session');
      end if;
      if c.basis = 'share' then
        v_worth := public.session_fee_worth(c.session_id, t.currency);
        -- the amount was reckoned from a worth that is no longer the one of now
        if p_line ->> 'worth_minor' <> v_worth::text then
          raise exception 'the worth of the session changed since it was read' using errcode = 'DK409',
                detail = jsonb_build_object('revision', t.revision, 'reason', 'lines_changed')::text;
        end if;
      end if;
      -- what was confirmed for the session so far, its earlier corrections with it
      v_amount := v_amount - c.fee_minor - coalesce((
        select sum(l.fee_minor) from public.session_fee_lines l join public.session_fee_statements x on x.id = l.statement_id
         where l.corrects_line_id = c.id and x.state = 'confirmed'), 0);
      delete from public.session_fee_lines l where l.statement_id = t.id and l.corrects_line_id = c.id;
      v_replaced := found;
      -- a worth that is again what was paid for takes the correction off
      if v_amount = 0 and not (v_replaced and v_worth is not null) then
        perform public.refuse('DKO18', '{"reason": "nothing_to_correct"}'::jsonb, 'the session is already paid that amount');
      end if;
      insert into public.session_fee_lines (workspace_id, statement_id, kind, session_id, practitioner_id, engagement_id, service_id,
        day, starts_at, minutes, fee_minor, label, corrects_line_id, worth_minor)
      select t.workspace_id, t.id, 'correction', c.session_id, c.practitioner_id, c.engagement_id, c.service_id,
        c.day, c.starts_at, c.minutes, v_amount, v_label, c.id, v_worth where v_amount <> 0;
    elsif p_line ->> 'kind' = 'adjustment' then
      v_amount := case when p_line ->> 'amount_minor' ~ '^-?[0-9]{1,9}$' then (p_line ->> 'amount_minor')::bigint end;
      if coalesce(v_amount, 0) = 0 then
        perform public.refuse('DKO18', '{"reason": "amount"}'::jsonb, 'an adjustment is an amount other than zero');
      end if;
      select array_agg(distinct e.practitioner_id) into v_teachers
        from public.session_practitioner_engagement_suppliers l join public.session_practitioner_engagements e on e.id = l.engagement_id
       where l.workspace_id = p_workspace_id and l.supplier_id = t.supplier_id;
      if v_teacher is not null and not v_teacher = any (v_teachers) then
        perform public.refuse('DKO18', '{"reason": "teacher_unknown"}'::jsonb, 'this supplier does not send that teacher');
      end if;
      -- with one teacher there is nobody else it can be about; with several, one about nobody is the supplier's alone
      if v_teacher is null and cardinality(v_teachers) = 1 then
        v_teacher := v_teachers[1];
      end if;
      insert into public.session_fee_lines (workspace_id, statement_id, kind, practitioner_id, fee_minor, label)
      values (t.workspace_id, t.id, 'adjustment', v_teacher, v_amount, v_label);
    else
      perform public.refuse('DKO18', '{"reason": "line_kind"}'::jsonb, 'a line written by hand is an adjustment or a correction');
    end if;
  end if;
  update public.session_fee_statements x set revision = x.revision + 1 where x.id = t.id;
  return public.purchase_request_end(p_workspace_id, p_request_id, 'fee_line', v_digest, public.session_fee_answer(t.id, 'done'));
end;
$function$
