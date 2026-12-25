-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.me_own_work(p_me uuid, p_key text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (select 1 from public.project_entries e join public.members m on m.workspace_id = e.workspace_id and m.id = e.worker
                  where e.id = case when p_key ~ '^project:[0-9a-f-]{36}$' then substr(p_key, 9)::uuid end
                    and e.kind in ('Time', 'Event') and e.supplier is null and m.user_id = p_me)
$function$
