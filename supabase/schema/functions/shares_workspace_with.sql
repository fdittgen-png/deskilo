-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.shares_workspace_with(other uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (
    select 1
    from public.members me
    join public.members them on me.workspace_id = them.workspace_id
    where me.user_id = auth.uid() and them.user_id = other
      and me.status in ('active','paused')
      and them.status in ('active','paused')
  );
$function$
