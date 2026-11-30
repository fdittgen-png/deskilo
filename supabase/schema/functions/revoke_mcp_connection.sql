-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.revoke_mcp_connection(p_client_id text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_out jsonb;
begin
  perform public.mcp_require_native();
  if p_client_id is null then raise exception 'name the assistant to disconnect'; end if;
  v_out := public.mcp_invalidate_consent(auth.uid(), p_client_id, null, 'connection_revoked', 'self');
  return v_out || jsonb_build_object('status',
    case when (v_out->>'connections')::int > 0 then 'revoked' else 'unchanged' end);
end;
$function$
