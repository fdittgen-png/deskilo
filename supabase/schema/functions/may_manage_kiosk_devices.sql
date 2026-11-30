-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.may_manage_kiosk_devices(p_workspace_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select auth.uid() is not null and not public.mcp_is_delegated() and (
    public.has_permission(p_workspace_id, 'operateKiosk')
    or exists (select 1 from public.members m
                where m.workspace_id = p_workspace_id and m.user_id = auth.uid()
                  and m.status = 'active' and (m.is_owner or m.co_owner = 'active')))
$function$
