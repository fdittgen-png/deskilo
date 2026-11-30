-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_record_reservation_origin(p_reservation_id uuid, p_workspace_id uuid, p_member_id uuid, p_client_id text, p_request_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if p_reservation_id is null or p_client_id is null or p_request_id is null then
    return;
  end if;
  insert into public.reservation_origins
    (reservation_id, workspace_id, member_id, channel, client_id, client_name, request_id)
  values (p_reservation_id, p_workspace_id, p_member_id, 'assistant', p_client_id,
          left(coalesce(nullif(btrim((select k.name from public.mcp_clients k where k.client_id = p_client_id)), ''),
                        p_client_id), 200),
          p_request_id)
  on conflict (reservation_id) do nothing;
end;
$function$
