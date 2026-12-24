-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_link_asker_agrees(p_asked_by uuid, p_business uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (select 1 from public.members m
                  where m.id = p_asked_by and m.workspace_id = p_business and m.status = 'active' and (m.is_admin or m.is_owner))
$function$
