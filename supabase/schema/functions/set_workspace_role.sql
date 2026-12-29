-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.set_workspace_role(p_workspace_id uuid, p_key text, p_permissions text[], p_names jsonb DEFAULT '{}'::jsonb, p_sort_order integer DEFAULT 0, p_active boolean DEFAULT true)
 RETURNS uuid
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select (public.request_workspace_role(p_workspace_id, p_key, p_permissions, p_names, p_sort_order, p_active) ->> 'role_id')::uuid;
$function$
