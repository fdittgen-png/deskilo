-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.create_expense_schedule(p_workspace_id uuid, p_title text, p_amount_cents integer, p_starts_on date, p_unit text, p_every integer DEFAULT 1, p_repeat_count integer DEFAULT NULL::integer, p_ends_on date DEFAULT NULL::date, p_description text DEFAULT ''::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_actor public.members;
  v_id uuid;
  v_event_id uuid;
begin
  if not public.feature_effective(p_workspace_id, 'scheduledExpenses') then
    raise exception 'scheduled expenses are disabled in this workspace';
  end if;
  select * into v_actor from public.members
    where workspace_id = p_workspace_id and user_id = auth.uid() and status = 'active';
  if v_actor.id is null then raise exception 'not an active member'; end if;
  if p_amount_cents <= 0 then raise exception 'amount must be positive'; end if;
  if char_length(trim(p_title)) not between 1 and 80 then
    raise exception 'title must be 1–80 characters';
  end if;
  if p_unit not in ('day','week','month','year') then raise exception 'unknown unit'; end if;
  if p_every is null or p_every not between 1 and 365 then
    raise exception 'interval must be between 1 and 365';
  end if;
  if p_repeat_count is not null and p_repeat_count not between 1 and 500 then
    raise exception 'repetitions must be between 1 and 500';
  end if;
  if p_ends_on is not null and p_ends_on < p_starts_on then
    raise exception 'the end date lies before the start';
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
  return v_id;
end;
$function$
