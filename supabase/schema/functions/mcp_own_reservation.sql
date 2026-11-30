-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_own_reservation(c mcp_call_context, p_args jsonb, OUT reservation_id uuid, OUT refusal jsonb)
 RETURNS record
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  select r.id into reservation_id from public.reservations r
   where r.id = public.mcp_uuid_arg(p_args, 'reservation_id')
     and r.workspace_id = c.workspace_id and r.member_id = c.member_id
     for update;
  if reservation_id is null then
    refusal := public.mcp_outcome('not_found', null, 'not_found');
  elsif p_args ? 'expected_state'
        and p_args->>'expected_state' is distinct from public.mcp_reservation_digest(reservation_id) then
    refusal := public.mcp_outcome('conflict', public.mcp_reservation_view(reservation_id), 'stale');
  end if;
end;
$function$
