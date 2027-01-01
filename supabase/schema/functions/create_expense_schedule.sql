-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.create_expense_schedule(p_workspace_id uuid, p_title text, p_amount_cents integer, p_starts_on date, p_unit text, p_every integer DEFAULT 1, p_repeat_count integer DEFAULT NULL::integer, p_ends_on date DEFAULT NULL::date, p_description text DEFAULT ''::text, p_request_id uuid DEFAULT NULL::uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_actor public.members;
  v_done jsonb;
  v_id uuid;
  v_event_id uuid;
begin
  if not public.feature_effective(p_workspace_id, 'scheduledExpenses') then
    raise exception 'scheduled expenses are disabled in this workspace' using errcode = 'DKG01', detail = '{"feature": "scheduledExpenses"}';
  end if;
  select * into v_actor from public.members
    where workspace_id = p_workspace_id and user_id = auth.uid() and status = 'active';
  if v_actor.id is null then raise exception 'not an active member' using errcode = 'DKN01'; end if;
  if p_request_id is not null then
    v_done := public.command_request_begin(p_workspace_id, p_request_id, 'create_expense_schedule',
      md5(jsonb_build_array(auth.uid(), trim(p_title), p_amount_cents, p_starts_on, p_unit, p_every, p_repeat_count, p_ends_on,
                            coalesce(p_description, ''))::text));
    if v_done is not null then return (v_done ->> 'id')::uuid; end if;
  end if;
  if p_amount_cents <= 0 then
    raise exception 'amount must be positive' using errcode = 'DKG11', detail = '{"field": "amount_cents", "reason": "out_of_range"}';
  end if;
  if char_length(trim(p_title)) not between 1 and 80 then
    raise exception 'title must be 1–80 characters' using errcode = 'DKG11', detail = '{"field": "title", "reason": "out_of_range"}';
  end if;
  if p_unit not in ('day','week','month','year') then
    raise exception 'unknown unit' using errcode = 'DKG11', detail = '{"field": "unit", "reason": "unknown"}';
  end if;
  if p_every is null or p_every not between 1 and 365 then
    raise exception 'interval must be between 1 and 365' using errcode = 'DKG11', detail = '{"field": "every", "reason": "out_of_range"}';
  end if;
  if p_repeat_count is not null and p_repeat_count not between 1 and 500 then
    raise exception 'repetitions must be between 1 and 500' using errcode = 'DKG11',
      detail = '{"field": "repeat_count", "reason": "out_of_range"}';
  end if;
  if p_ends_on is not null and p_ends_on < p_starts_on then
    raise exception 'the end date lies before the start' using errcode = 'DKG11', detail = '{"field": "ends_on", "reason": "before_start"}';
  end if;

  if p_request_id is null then
    -- Without an id the state alone tells a repeat: one at a time for this person, then the same agreement still waiting.
    perform pg_advisory_xact_lock(hashtextextended('create_expense_schedule:' || v_actor.id::text, 0));
    select s.id into v_id from public.expense_schedules s join public.events e on e.id = s.event_id and e.status = 'pending'
     where s.workspace_id = p_workspace_id and s.member_id = v_actor.id and s.status = 'pending'
       and s.title = trim(p_title) and s.description = coalesce(p_description, '') and s.amount_cents = p_amount_cents
       and s.starts_on = p_starts_on and s.ends_on is not distinct from p_ends_on
       and s.unit = p_unit and s.every = p_every and s.repeat_count is not distinct from p_repeat_count
     limit 1;
    if v_id is not null then
      raise exception 'the same agreement already waits for a decision' using errcode = 'DK409',
        detail = jsonb_build_object('reason', 'already_waiting', 'schedule_id', v_id)::text;
    end if;
  end if;

  insert into public.expense_schedules
    (workspace_id, member_id, title, description, amount_cents,
     starts_on, ends_on, unit, every, repeat_count)
  values (p_workspace_id, v_actor.id, trim(p_title), coalesce(p_description, ''),
          p_amount_cents, p_starts_on, p_ends_on, p_unit, p_every, p_repeat_count)
  returning id into v_id;

  insert into public.events
    (workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
  values (p_workspace_id, 'expense_schedule', 'submitted', v_actor.id, v_actor.id,
          jsonb_build_object(
            'schedule_id', v_id, 'title', trim(p_title),
            'amount_cents', p_amount_cents, 'note', coalesce(p_description, ''),
            'starts_on', p_starts_on, 'ends_on', p_ends_on,
            'unit', p_unit, 'every', p_every, 'repeat_count', p_repeat_count),
          'pending')
  returning id into v_event_id;
  update public.expense_schedules set event_id = v_event_id where id = v_id;
  if p_request_id is not null then
    perform public.command_request_end(p_workspace_id, p_request_id, jsonb_build_object('id', v_id));
  end if;
  return v_id;
end;
$function$
