-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_disclosure_status()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if public.mcp_is_delegated() then
    raise exception 'the disclosure maximum is managed in the Deskilo app, not by an assistant';
  end if;
  perform public.require_database_reviewer();
  return jsonb_build_object(
    'optional_fields', to_jsonb(public.mcp_disclosure_ceiling()),
    'available_fields', to_jsonb(public.mcp_optional_field_names()));
end;
$function$
