-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.configuration_rows_import(p_workspace_id uuid, p_ws jsonb, p_tables jsonb, p_mode text)
 RETURNS jsonb
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select public.configuration_settings_import(p_workspace_id, p_ws, p_tables->'business_settings', p_mode)
    || public.configuration_setup_import(p_workspace_id, p_tables->'workspace_setup_journeys')
    || public.configuration_session_weeks(p_workspace_id, p_tables->'session_settings', p_mode, true)
    || public.configuration_lists_import(p_workspace_id, p_tables, p_mode, false);
$function$
