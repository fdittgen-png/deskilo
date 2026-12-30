-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_room_reservation_decided()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if new.type <> 'session_room_reservation' or old.status <> 'pending' or new.status = 'pending' then
    return new;
  end if;
  update public.session_room_reservations
     set state = case when new.status = 'confirmed' then 'reserved' else 'cancelled' end,
         state_reason = case new.status when 'confirmed' then null when 'rejected' then 'declined' else 'lapsed' end,
         cancelled_at = case when new.status = 'confirmed' then null else public.business_now(new.workspace_id) end
   where workspace_id = new.workspace_id and event_id = new.id and state = 'requested';
  return new;
end;
$function$
