-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.booking_change_grant(p_reservation_id uuid, OUT acting_member_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_res public.reservations;
begin
  if exists (select 1 from public.reservations r join public.members m on m.id = r.member_id
              where r.id = p_reservation_id and m.user_id = auth.uid()) then
    return;
  end if;
  select r.* into v_res from public.reservations r where r.id = p_reservation_id;
  -- the same view of the places as in cancel_reservation: a booking in a place hidden from the desk is unknown to it
  if v_res.id is not null and public.has_permission(v_res.workspace_id, 'manageReservations')
     and public.reservation_place_visible(v_res.workspace_id, v_res.member_id, v_res.seat_id, v_res.desk_id,
                                          v_res.office_id, v_res.level_id, v_res.removed_place_hidden) then
    select m.id into acting_member_id from public.members m
     where m.workspace_id = v_res.workspace_id and m.user_id = auth.uid() and m.status = 'active';
  end if;
  if acting_member_id is null then
    raise exception 'not your reservation' using errcode = 'DKK29';
  end if;
end
$function$
