-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_cursor(p_operation text, p_workspace_id uuid, p_at timestamp with time zone, p_id uuid)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select translate(encode(convert_to(jsonb_build_object('o', p_operation, 'w', p_workspace_id,
    'a', p_at, 'i', p_id)::text, 'UTF8'), 'base64'), E'\n', '');
$function$
