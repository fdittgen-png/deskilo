-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.configuration_row_key(p_table text, p_workspace_id uuid, p_id uuid)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select 'r' || left(encode(sha256(convert_to('configuration-row:' || p_table || ':' || p_workspace_id || ':' || p_id, 'UTF8')), 'hex'), 32);
$function$
