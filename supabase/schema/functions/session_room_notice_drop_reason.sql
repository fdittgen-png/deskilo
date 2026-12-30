-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_room_notice_drop_reason(p_n session_notices)
 RETURNS text
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_r public.session_room_reservations;
begin
  select * into v_r from public.session_room_reservations r
   where r.workspace_id = p_n.workspace_id and r.id = p_n.room_reservation_id;
  if v_r.id is null or v_r.state = 'cancelled'
     or (v_r.room_id, v_r.starts_at, v_r.ends_at) is distinct from
        ((p_n.facts ->> 'room_id')::uuid, (p_n.facts ->> 'starts_at')::timestamptz, (p_n.facts ->> 'ends_at')::timestamptz)
     or exists (select 1 from public.session_notices n
                 where n.workspace_id = p_n.workspace_id and n.room_reservation_id = p_n.room_reservation_id
                   and n.revision > p_n.revision) then
    return 'superseded';
  end if;
  if not exists (select 1 from public.session_practitioners p
                  where p.workspace_id = v_r.workspace_id and p.id = v_r.practitioner_id and p.member_id = p_n.member_id) then
    return 'no_recipient';
  end if;
  return case when v_r.ends_at <= public.business_now(p_n.workspace_id) then 'lapsed' end;
end;
$function$
