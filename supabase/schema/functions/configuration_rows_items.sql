-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.configuration_rows_items(p_workspace_id uuid, p_table text, p_rows jsonb, p_mode text)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select public.configuration_rows_items_beside(p_workspace_id, p_table, p_rows, p_mode, '{}'::jsonb);
$function$
