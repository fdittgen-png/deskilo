-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.event_types_in_view()
 RETURNS TABLE(ws_id uuid, event_type text)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with types as materialized (
    select (regexp_matches(pg_get_constraintdef(c.oid), '''([a-z_]+)''', 'g'))[1] as type_name
      from pg_constraint c
     where c.conname = 'events_type_check' and c.conrelid = 'public.events'::regclass
  ), type_perms as materialized (
    select types.type_name, unnest(public.event_type_view_permissions(types.type_name)) as perm
      from types
  ), wanted as materialized (
    select distinct type_perms.perm from type_perms
  ), held as materialized (
    select m.workspace_id, wanted.perm
      from public.members m cross join wanted
     where m.user_id = auth.uid() and m.status = 'active'
       and (public.has_permission_raw(m.workspace_id, wanted.perm)
            or (wanted.perm = 'deployToDev'
                and public.has_permission_raw(m.workspace_id, 'deployToProd')))
  )
  select distinct held.workspace_id, type_perms.type_name
    from held join type_perms on type_perms.perm = held.perm;
$function$
