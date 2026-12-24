-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.absence_ask(p_absence member_absences, p_me uuid, p_last_day date, p_ends_at timestamp with time zone)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_event uuid;
begin
  insert into public.events (workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
  values (p_absence.workspace_id, 'member_absence', 'submitted', p_me, p_absence.member_id,
          jsonb_build_object('absence_id', p_absence.id, 'starts_at', p_absence.starts_at, 'ends_at', p_ends_at,
                             'first_day', p_absence.first_day, 'last_day', p_last_day, 'extends', p_absence.state = 'approved'),
          'pending')
  on conflict ((payload ->> 'absence_id')) where type = 'member_absence' and status = 'pending' do nothing
  returning id into v_event;
  if v_event is null then
    perform public.refuse('DKO19', '{"reason": "asked"}'::jsonb, 'more days of this absence are already asked for');
  end if;
  update public.member_absences set event_id = v_event where id = p_absence.id;
end;
$function$
