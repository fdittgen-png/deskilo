-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.set_mcp_disclosure_maximum(p_fields text[])
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_fields text[];
begin
  if public.mcp_is_delegated() then
    raise exception 'the disclosure maximum is managed in the Deskilo app, not by an assistant';
  end if;
  perform public.require_database_reviewer();
  v_fields := public.mcp_clean_optional_fields(p_fields);
  update public.mcp_disclosure_maximum set optional_fields = v_fields where singleton;
  insert into public.database_authority_audit (installation_id, action, actor, detail)
  values (public.installation_id(), 'disclosure_maximum_saved', 'admin:' || auth.uid(),
          jsonb_build_object('optional_fields', to_jsonb(v_fields)));
  return jsonb_build_object('status', 'saved', 'optional_fields', to_jsonb(v_fields));
end;
$function$
