-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.reservation_request_outcome(p_workspace_id uuid, p_client_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_member public.members;
  v_request public.reservation_requests;
  v_reservation public.reservations;
begin
  if auth.uid() is null then raise exception 'not authenticated'; end if;
  if p_client_request_id is null then raise exception 'a lookup needs the request id'; end if;
  select * into v_member from public.members
   where workspace_id = p_workspace_id and user_id = auth.uid()
     and status = 'active';
  if v_member.id is null then raise exception 'not an active member'; end if;
  select * into v_request from public.reservation_requests
   where workspace_id = p_workspace_id and client_request_id = p_client_request_id;
  -- Another member's request reads exactly like no request: the id
  -- discloses nothing about anybody else's bookings.
  if v_request.client_request_id is null or v_request.member_id <> v_member.id then
    return jsonb_build_object('status', 'absent', 'retention_days', 90);
  end if;
  if v_request.reservation_id is null then
    return jsonb_build_object('status', 'in_progress', 'claimed_at', v_request.claimed_at,
                              'retention_days', 90);
  end if;
  select * into v_reservation from public.reservations where id = v_request.reservation_id;
  return jsonb_build_object('status', 'committed',
    'reservation_id', v_request.reservation_id,
    'claimed_at', v_request.claimed_at,
    'reservation_status', v_reservation.status,
    'starts_at', v_reservation.starts_at,
    'ends_at', v_reservation.ends_at,
    'retention_days', 90);
end;
$function$
