-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.client_record_customer(p_workspace_id uuid, p_member_id uuid)
 RETURNS TABLE(id uuid, workspace_id uuid)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select c.id, c.workspace_id from public.members c where c.workspace_id = p_workspace_id and c.id = p_member_id
$function$
