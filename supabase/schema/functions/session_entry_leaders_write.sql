-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_entry_leaders_write(p_entry_id uuid, p_leaders jsonb)
 RETURNS void
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with asked as (
    select (x ->> 'practitioner_id')::uuid as practitioner_id, x ->> 'role' as role, (o - 1)::int as position
      from jsonb_array_elements(p_leaders) with ordinality y(x, o)
  ), gone as (
    delete from public.session_entry_leaders l
     where l.entry_id = p_entry_id and not exists (select 1 from asked a where a.practitioner_id = l.practitioner_id)
  ), kept as (
    update public.session_entry_leaders l set role = a.role, position = a.position from asked a
     where l.entry_id = p_entry_id and l.practitioner_id = a.practitioner_id
       and (l.role, l.position) is distinct from (a.role, a.position)
  )
  insert into public.session_entry_leaders (workspace_id, entry_id, practitioner_id, role, position)
  select e.workspace_id, e.id, a.practitioner_id, a.role, a.position
    from asked a join public.session_timetable_entries e on e.id = p_entry_id
   where not exists (select 1 from public.session_entry_leaders l where l.entry_id = e.id and l.practitioner_id = a.practitioner_id)
$function$
