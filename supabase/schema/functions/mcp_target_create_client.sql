-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_target_create_client(p_workspace_id uuid, p_args jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_name text;
begin
  perform public.mcp_setup_arguments(p_args, array['workspace_id', 'request_id', 'first_name', 'last_name']);
  v_name := public.managed_identity_name(public.managed_identity_clean(jsonb_strip_nulls(jsonb_build_object(
    'first_name', p_args ->> 'first_name', 'last_name', p_args ->> 'last_name'))));
  if v_name = '' then
    perform public.refuse('DKS02', '{"reason": "client_name"}'::jsonb, 'a new client needs a name');
  end if;
  return jsonb_build_object('kind', 'member', 'name', v_name, 'revision', '');
end;
$function$
