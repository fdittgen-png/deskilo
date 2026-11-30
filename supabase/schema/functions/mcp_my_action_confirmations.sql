-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_my_action_confirmations(p_answered_since timestamp with time zone)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if auth.uid() is null then raise exception 'not authenticated' using errcode = '42501'; end if;
  if auth.jwt() ? 'client_id' then raise exception 'confirmations are answered in the Deskilo app' using errcode = 'DKN01'; end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object(
      'id', c.id,
      'status', case when c.status = 'pending' and c.expires_at <= now() then 'expired' else c.status end,
      'operation', c.operation,
      'workspace_id', c.workspace_id,
      'workspace_name', (select name from public.workspaces where id = c.workspace_id),
      'client_name', (select name from public.mcp_clients where client_id = c.client_id),
      'preview', c.preview,
      'created_at', c.created_at,
      'expires_at', c.expires_at) order by c.created_at desc)
      from public.mcp_action_confirmations c
     where c.local_user_id = auth.uid()
       and ((c.status = 'pending' and c.expires_at > now()) or c.created_at >= p_answered_since)), '[]'::jsonb);
end;
$function$
