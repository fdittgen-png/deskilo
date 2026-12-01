-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_get_action_confirmation(p_confirmation_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_c public.mcp_action_confirmations;
begin
  if auth.uid() is null then raise exception 'not authenticated'; end if;
  if auth.jwt() ? 'client_id' then raise exception 'confirmations are answered in the Deskilo app'; end if;
  select * into v_c from public.mcp_action_confirmations
   where id = p_confirmation_id and local_user_id = auth.uid();
  if v_c.id is null then return jsonb_build_object('status', 'not_found'); end if;
  return jsonb_build_object(
    'id', v_c.id,
    'status', case when v_c.status = 'pending' and v_c.expires_at <= now() then 'expired' else v_c.status end,
    'operation', v_c.operation,
    'workspace_id', v_c.workspace_id,
    'workspace_name', (select name from public.workspaces where id = v_c.workspace_id),
    'client_name', (select name from public.mcp_clients where client_id = v_c.client_id),
    'preview', v_c.preview,
    'expires_at', v_c.expires_at);
end;
$function$
