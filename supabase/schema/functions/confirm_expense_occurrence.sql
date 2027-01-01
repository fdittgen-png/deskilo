-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.confirm_expense_occurrence(p_occurrence_id uuid, p_amount_cents integer, p_reason text DEFAULT ''::text, p_note text DEFAULT NULL::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_o public.expense_occurrences;
  v_s public.expense_schedules;
  v_actor public.members;
  v_event_id uuid;
  v_note text;
begin
  -- held before its state is read: of two confirmations at once the second reads what the first made of it
  select * into v_o from public.expense_occurrences where id = p_occurrence_id for update;
  if v_o.id is null then raise exception 'unknown occurrence'; end if;
  select * into v_s from public.expense_schedules where id = v_o.schedule_id;
  if v_s.origin = 'workspace_contract' then
    raise exception 'a contract occurrence is matched to the supplier invoice, not confirmed as an outlay';
  end if;
  select * into v_actor from public.members
    where id = v_o.member_id and user_id = auth.uid() and status = 'active';
  if v_actor.id is null then raise exception 'only the member who scheduled it'; end if;
  if v_o.status not in ('awaiting_member', 'rejected') then
    raise exception 'occurrence already handled' using errcode = 'DKD01';
  end if;
  if p_amount_cents is null or p_amount_cents <= 0 then
    raise exception 'amount must be positive';
  end if;
  v_note := coalesce(p_note, v_o.note);

  if p_amount_cents = v_s.amount_cents and v_o.status = 'awaiting_member' then
    -- Exactly what the validated schedule says: born settled.
    insert into public.events
      (workspace_id, type, action, actor_member_id, subject_member_id,
       payload, status, decided_at)
    values (v_o.workspace_id, 'expense', 'submitted', v_actor.id, v_actor.id,
            jsonb_build_object(
              'amount_cents', p_amount_cents,
              'category', 'scheduled',
              'note', v_s.title || case when v_note = '' then '' else ' — ' || v_note end,
              'schedule_id', v_s.id,
              'occurrence_id', v_o.id,
              'auto_validated', true),
            'confirmed', public.business_now(v_o.workspace_id))
    returning id into v_event_id;
    insert into public.ledger_entries
      (workspace_id, member_id, kind, category, amount_cents, description,
       period, event_id, occurred_on)
    values (v_o.workspace_id, v_o.member_id, 'credit', 'expense',
            p_amount_cents,
            v_s.title || case when v_note = '' then '' else ' — ' || v_note end,
            to_char(v_o.due_on, 'YYYY-MM'), v_event_id, v_o.due_on);
    update public.expense_occurrences
       set status = 'added', amount_cents = p_amount_cents,
           note = v_note, event_id = v_event_id
     where id = v_o.id;
  else
    -- A different amount (or a resend after a reject): explain, then the
    -- expense validation rules decide.
    if char_length(trim(coalesce(p_reason, ''))) = 0 then
      raise exception 'a different amount needs an explanation';
    end if;
    insert into public.events
      (workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
    values (v_o.workspace_id, 'expense', 'submitted', v_actor.id, v_actor.id,
            jsonb_build_object(
              'amount_cents', p_amount_cents,
              'category', 'scheduled',
              'note', v_s.title || case when v_note = '' then '' else ' — ' || v_note end,
              'schedule_id', v_s.id,
              'occurrence_id', v_o.id,
              'scheduled_amount_cents', v_s.amount_cents,
              'deviation_reason', trim(p_reason),
              'period', to_char(v_o.due_on, 'YYYY-MM'),
              'paid_on', v_o.due_on),
            'pending')
    returning id into v_event_id;
    update public.expense_occurrences
       set status = 'pending_validation', amount_cents = p_amount_cents,
           note = v_note, deviation_reason = trim(p_reason), event_id = v_event_id
     where id = v_o.id;
  end if;
end;
$function$
