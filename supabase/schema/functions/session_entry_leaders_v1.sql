-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_entry_leaders_v1(p_workspace_id uuid, p_entry_id uuid, p_recurrence_date date DEFAULT NULL::date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  e public.session_timetable_entries;
  x public.session_timetable_exceptions;
  v_session uuid;
  v_named jsonb;
begin
  perform public.session_timetable_guard(p_workspace_id);
  select * into e from public.session_timetable_entries t where t.workspace_id = p_workspace_id and t.id = p_entry_id;
  if e.id is null then
    raise exception 'no such timetable entry' using errcode = 'DKO01', detail = 'entry_unknown';
  end if;
  select jsonb_agg(jsonb_build_object('practitioner_id', p.id, 'name', p.display_name, 'role', l.role) order by l.position)
    into v_named from public.session_entry_leaders l join public.session_practitioners p on p.id = l.practitioner_id
   where l.entry_id = e.id;
  if p_recurrence_date is not null then
    select * into x from public.session_timetable_exceptions t where t.entry_id = e.id and t.recurrence_date = p_recurrence_date;
    select s.id into v_session from public.sessions s
     where s.entry_id = e.id and s.recurrence_date = p_recurrence_date and s.occurrence_index = 0;
  end if;
  return jsonb_build_object('entry_id', e.id, 'revision', e.revision, 'capacity', e.capacity, 'leaders', v_named,
    'max_leaders', public.setting_value(p_workspace_id, 'sessions.max_leaders'),
    'date', case when p_recurrence_date is not null then jsonb_build_object(
      'recurrence_date', p_recurrence_date, 'kind', x.kind, 'session_id', v_session,
      -- who leads that date, and whether the date says so itself
      'leaders', (select jsonb_agg(jsonb_build_object('practitioner_id', p.id, 'name', p.display_name, 'role', y ->> 'role') order by o)
                    from jsonb_array_elements(public.session_leaders_led_by(
                           coalesce(x.leaders, public.session_entry_leaders_list(e.id)), coalesce(x.practitioner_id, e.practitioner_id)))
                         with ordinality z(y, o)
                    join public.session_practitioners p on p.id = (y ->> 'practitioner_id')::uuid),
      'own_leaders', x.leaders is not null or x.practitioner_id is not null,
      'capacity', coalesce(x.capacity, e.capacity), 'own_capacity', x.capacity is not null,
      'booked', public.session_places_taken(v_session)) end);
end;
$function$
