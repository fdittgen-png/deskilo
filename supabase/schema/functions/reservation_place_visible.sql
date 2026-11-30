-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.reservation_place_visible(p_workspace uuid, p_member uuid, p_seat uuid, p_desk uuid, p_office uuid, p_level uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  select public.reservation_place_visible(p_workspace, p_member, p_seat, p_desk, p_office, p_level, null);
$function$

CREATE OR REPLACE FUNCTION public.reservation_place_visible(p_workspace uuid, p_member uuid, p_seat uuid, p_desk uuid, p_office uuid, p_level uuid, p_removed_place_hidden boolean)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_caller public.members;
  v_desk uuid;
  v_office uuid;
  v_level uuid;
begin
  -- A booking names one place, or none (only its label is kept).
  if num_nonnulls(p_seat, p_desk, p_office, p_level) > 1 then return false; end if;
  -- A named place is a place of this business, or the answer is an unknown
  -- place's.
  if p_seat is not null and not exists (select 1 from public.seats s where s.id = p_seat and s.workspace_id = p_workspace)
     or p_desk is not null and not exists (select 1 from public.desks d where d.id = p_desk and d.workspace_id = p_workspace)
     or p_office is not null and not exists (select 1 from public.offices o where o.id = p_office and o.workspace_id = p_workspace)
     or p_level is not null and not exists (select 1 from public.levels l where l.id = p_level and l.workspace_id = p_workspace)
  then return false; end if;
  select m.* into v_caller from public.members m
   where m.workspace_id = p_workspace and m.user_id = auth.uid() and m.status in ('active', 'paused');
  if v_caller.id is null then return false; end if;
  -- 1: the member's own booking of exactly this place, or of no place.
  if v_caller.id = p_member and exists (
    select 1 from public.reservations r
     where r.workspace_id = p_workspace and r.member_id = v_caller.id
       and r.seat_id is not distinct from p_seat
       and r.desk_id is not distinct from p_desk
       and r.office_id is not distinct from p_office
       and r.level_id is not distinct from p_level
  ) then return true; end if;
  if v_caller.status <> 'active' then return false; end if;
  -- 2: a booking that names no place any more.
  if num_nonnulls(p_seat, p_desk, p_office, p_level) = 0 then
    return v_caller.is_owner or v_caller.is_admin
        or public.has_permission(p_workspace, 'manageSites')
        or p_removed_place_hidden is false
        or (p_removed_place_hidden is null and not exists (
              select 1 from public.levels l where l.workspace_id = p_workspace and l.kind = 'external'));
  end if;
  v_desk := coalesce(p_desk, (select s.desk_id from public.seats s where s.id = p_seat));
  v_office := coalesce(p_office, (select d.office_id from public.desks d where d.id = v_desk));
  v_level := coalesce(p_level, (select o.level_id from public.offices o where o.id = v_office));
  return public.place_visible_to(v_caller.id, v_office, case when v_office is null then v_level end);
end;
$function$
