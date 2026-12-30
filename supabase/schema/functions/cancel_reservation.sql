-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.cancel_reservation(p_reservation_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_res public.reservations;
  v_own boolean;
  v_actor public.members;
begin
  -- the decision locks the request before the booking; so does this
  perform 1 from public.events e
    where e.reservation_id = p_reservation_id and e.status = 'pending' and e.type in ('reservation', 'space_reservation')
    order by e.id for update;
  select r.* into v_res from public.reservations r
    where r.id = p_reservation_id for update;
  if v_res.id is null or not exists (select 1 from public.members m where m.id = v_res.member_id and m.user_id = auth.uid())
     and not public.reservation_place_visible(
       v_res.workspace_id, v_res.member_id, v_res.seat_id, v_res.desk_id, v_res.office_id, v_res.level_id, v_res.removed_place_hidden) then
    raise exception 'not your reservation' using errcode = 'DKK29';
  end if;

  select exists (
    select 1 from public.members m
    where m.id = v_res.member_id and m.user_id = auth.uid()
  ) into v_own;

  if not v_own and not public.has_permission(v_res.workspace_id, 'manageReservations') then
    raise exception 'not your reservation' using errcode = 'DKK29';
  end if;

  if public.rental_kept_from_caller(v_res) then perform public.rental_kept_refuse(); end if; if v_res.status not in ('reserved','checked_in') then
    raise exception 'not cancellable' using errcode = 'DKK30';
  end if;
  update public.reservations set status = 'cancelled' where id = p_reservation_id;
  -- nothing is left to decide
  update public.events e
     set status = 'withdrawn', decided_at = public.business_now(v_res.workspace_id), payload = e.payload || jsonb_build_object('withdrawn_by', coalesce(
           (select m.id from public.members m
             where m.workspace_id = v_res.workspace_id and m.user_id = auth.uid() and m.status = 'active'), v_res.member_id))
   where e.reservation_id = p_reservation_id and e.status = 'pending' and e.type in ('reservation', 'space_reservation');

  -- Overrule (#424): the log trigger just stamped the event with the
  -- displaced member as actor; attribute it to the admin who acted so
  -- the push fanout (below) and the feed tell the truth.
  if not v_own then
    select m.* into v_actor from public.members m
      where m.workspace_id = v_res.workspace_id
        and m.user_id = auth.uid() and m.status = 'active';
    if v_actor.id is not null then
      update public.events
        set actor_member_id = v_actor.id
        where reservation_id = p_reservation_id
          and type = 'reservation' and action = 'cancelled';
    end if;
  end if;
end;
$function$
