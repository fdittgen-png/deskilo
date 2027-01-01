-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.look_open(p_workspace_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with recursive reached(id) as (
    select p_workspace_id
    union
    select n.id from reached r
      join public.shown_businesses s on s.workspace_id = r.id
     cross join lateral (select unnest(s.related) union all
                         select m.workspace_id from public.members m where m.user_id in (s.owner_user, s.member_user)) n(id))
  select not exists (select 1 from reached r where not exists (select 1 from public.shown_businesses s where s.workspace_id = r.id))
     and not exists (select 1 from reached r join public.shown_businesses s on s.workspace_id = r.id
                      where public.look_runs_the_server(s.owner_user) or public.look_runs_the_server(s.member_user))
$function$
