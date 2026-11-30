-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.log_reservation_event()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_action text;
begin
  if tg_op = 'INSERT' then
    v_action := 'created';
  elsif new.status = 'cancelled' and old.status <> 'cancelled' then
    v_action := 'cancelled';
  elsif new.status <> old.status
     or new.ends_at <> old.ends_at
     or new.starts_at <> old.starts_at then
    v_action := 'modified';
  else
    return new;
  end if;
  insert into public.events
    (workspace_id, type, action, actor_member_id, subject_member_id,
     reservation_id, payload, status)
  values
    (new.workspace_id, 'reservation', v_action, new.member_id, new.member_id,
     new.id,
     jsonb_build_object(
       'starts_at', new.starts_at, 'ends_at', new.ends_at,
       'status', new.status, 'seat_id', new.seat_id, 'office_id', new.office_id
     ),
     'applied');
  return new;
end;
$function$
