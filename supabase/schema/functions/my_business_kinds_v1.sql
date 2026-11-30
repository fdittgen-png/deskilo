-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.my_business_kinds_v1()
 RETURNS TABLE(workspace_id uuid, kind text)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select v.workspace_id, v.value #>> '{}'
    from public.setting_values v
    join public.members m
      on m.workspace_id = v.workspace_id and m.user_id = auth.uid() and m.status = 'active'
   where auth.uid() is not null and not public.mcp_is_delegated()
     and v.key = 'business.kind' and v.scope = 'workspace' and v.valid_to is null
$function$
