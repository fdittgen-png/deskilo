-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.admin_create_reservation_for(p_workspace_id uuid, p_subject_member_id uuid, p_seat_id uuid, p_starts_at timestamp with time zone, p_ends_at timestamp with time zone, p_level_id uuid DEFAULT NULL::uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_actor public.members;
  v_res_id uuid;
  v_event_id uuid;
begin
  select * into v_actor from public.members
    where workspace_id = p_workspace_id and user_id = auth.uid()
      and status = 'active' and (is_admin or is_owner
          or public.member_has_permission(members.id, 'manageReservations'));
  if v_actor.id is null then raise exception 'not an admin of this workspace' using errcode = 'DKN01'; end if;
  if not public.feature_effective(p_workspace_id, 'placeBooking') then
    raise exception 'place booking is off in this workspace' using errcode = '55000';
  end if;
  if not exists (
    select 1 from public.members
    where id = p_subject_member_id and workspace_id = p_workspace_id and status = 'active'
  ) then raise exception 'unknown subject member' using errcode = 'DKN04'; end if;
  if p_level_id is null and p_subject_member_id <> v_actor.id
     and p_subject_member_id::text is distinct from current_setting('deskilo.guest_pass_booking', true) then
    perform public.require_feature(p_workspace_id, 'bookForOthers');
  end if;
  if (p_seat_id is null) = (p_level_id is null) then
    raise exception 'exactly one of seat or level required' using errcode = 'DKK41';
  end if;
  perform public.enforce_booking_rules(p_workspace_id, p_starts_at, p_ends_at, false, 
        case when public.booking_place_hidden(p_subject_member_id, p_seat_id, null, null, null) then null else p_seat_id end);

  if p_level_id is not null then
    if not public.level_booking_enabled(p_workspace_id) then
      raise exception 'level booking is not enabled' using errcode = 'DKK23';
    end if;
    if not (v_actor.is_owner or v_actor.co_owner = 'active')
       and not public.feature_effective(p_workspace_id, 'adminLevelAssign') then
      raise exception 'admins may not assign level reservations here' using errcode = 'DKK35';
    end if;
    if not exists (
      select 1 from public.levels l
      where l.id = p_level_id and l.workspace_id = p_workspace_id
        and l.bookable_as_whole
        and not public.booking_place_hidden(p_subject_member_id, null, null, null, l.id)
    ) then
      raise exception 'level not bookable as a whole' using errcode = 'DKK22';
    end if;
    if public.level_has_conflict(p_level_id, p_starts_at, p_ends_at) then
      raise exception 'the level has reservations in that period' using errcode = 'DKK26';
    end if;
  else
    -- #4148 -- a seat the member may not see is an unknown seat
    if public.booking_place_hidden(p_subject_member_id, p_seat_id, null, null, null) then
      raise exception 'unknown seat' using errcode = 'DKK41';
    end if;
    -- #5158: a blocked seat, its desk, office or level taken: one helper, one code (DKK07, DKK26)
    perform public.assert_place_free(p_seat_id, null, null, p_starts_at, p_ends_at);
  end if;

  insert into public.reservations
    (workspace_id, seat_id, level_id, member_id, starts_at, ends_at, status)
  values (p_workspace_id, p_seat_id, p_level_id, p_subject_member_id,
          p_starts_at, p_ends_at, 'reserved')
  returning id into v_res_id;
  perform public.assert_member_quota(p_subject_member_id, p_starts_at);

  -- a person without a login cannot confirm it: the booking stands as made
  update public.events set actor_member_id = v_actor.id,
         status = case when exists (select 1 from public.members m
                                     where m.id = p_subject_member_id and m.user_id is null) then 'applied' else 'pending' end
    where reservation_id = v_res_id and action = 'created';

  select id into v_event_id from public.events
    where reservation_id = v_res_id and action = 'created';
  return v_event_id;
end;
$function$
