-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.template_real_business(p_workspace_id uuid)
 RETURNS uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select case when w.pair_id is null or w.environment = 'prod' then w.id
              else (select r.id from public.workspaces r where r.pair_id = w.pair_id and r.environment = 'prod' order by r.id limit 1) end
    from public.workspaces w where w.id = p_workspace_id;
$function$
