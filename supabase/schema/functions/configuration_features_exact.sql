-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.configuration_features_exact(p_workspace_id uuid, p_mode text)
 RETURNS boolean
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  select p_mode = 'mirror' or p_workspace_id::text = any (string_to_array(coalesce(current_setting('deskilo.being_made', true), ''), ' '))
$function$
