-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_envelope(p_request_id uuid, p_operation text, p_workspace_id uuid, p_status text, p_data jsonb DEFAULT NULL::jsonb, p_code text DEFAULT NULL::text, p_fields jsonb DEFAULT NULL::jsonb)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  select jsonb_strip_nulls(jsonb_build_object(
    'schema_version', 1, 'request_id', p_request_id, 'operation', p_operation,
    'workspace_id', p_workspace_id, 'status', p_status,
    'data', public.mcp_project_data(p_operation, p_data,
              case when p_data is null then '{}'::text[]
                   else public.mcp_disclosed_fields(p_operation, p_workspace_id) end),
    'error', case when p_code is null then null
                  else jsonb_strip_nulls(jsonb_build_object('code', p_code, 'fields', p_fields)) end));
$function$
