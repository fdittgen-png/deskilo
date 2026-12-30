-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.check_in_reservation(p_reservation_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_res public.reservations;
  v_own boolean;
  v_rules jsonb;
  v_tz text;
  v_gran text;
  v_leeway interval;
begin
  select r.* into v_res from public.reservations r
    where r.id = p_reservation_id for update;
  if v_res.id is null then raise exception 'not your reservation' using errcode = 'DKK29'; end if;

  select exists (
    select 1 from public.members m
    where m.id = v_res.member_id and m.user_id = auth.uid()
  ) into v_own;

  if not v_own then
    -- The authorized-for-others path (0077): admin/owner + the
    -- bookForOthers feature (default ON, so ABSENT counts as ON).
    if not (
      public.has_permission(v_res.workspace_id, 'manageReservations')
      and public.feature_effective(v_res.workspace_id, 'bookForOthers')
    ) then
      raise exception 'not your reservation' using errcode = 'DKK29';
    end if;
  end if;

  if v_res.status <> 'reserved' then raise exception 'not in reserved state' using errcode = 'DKK36'; end if;

  -- Presence window (0077 → #573). Day-based and hours granularity: the
  -- slot IS the working day, so any same-workspace-day arrival counts
  -- as presence. Minute grids: the leeway widens to one grid step.
  select w.booking_rules, w.timezone into v_rules, v_tz
    from public.workspaces w where w.id = v_res.workspace_id;
  v_gran := v_rules->>'granularity';
  v_leeway := make_interval(mins => (public.setting_value(v_res.workspace_id, 'booking.check_in_leeway_minutes') #>> '{}')::int);
  if v_gran in ('minutes_5','minutes_15','minutes_30','minutes_60') then
    v_leeway := greatest(v_leeway,
      make_interval(mins => split_part(v_gran, '_', 2)::int));
  end if;
  if public.business_now(v_res.workspace_id) < v_res.starts_at - v_leeway
     and not (v_gran in ('half_day','full_day','hours')
              and (v_res.starts_at at time zone v_tz)::date
                  = (public.business_now(v_res.workspace_id) at time zone v_tz)::date) then
    raise exception 'check-in window not open yet' using errcode = 'DKK17';
  end if;
  if public.business_now(v_res.workspace_id) >= v_res.ends_at then
    raise exception 'check-in window closed' using errcode = 'DKK18';
  end if;

  -- One place at a time (#412): a forgotten check-out whose own end has
  -- passed completes itself (stamped at its own end, 0075 semantics)...
  update public.reservations
    set status = 'completed', checked_out_at = ends_at
    where member_id = v_res.member_id
      and id <> v_res.id
      and status = 'checked_in'
      and ends_at <= public.business_now(v_res.workspace_id);
  -- ...but check-ins still RUNNING elsewhere mean the member is
  -- physically somewhere else. #628: how many "elsewhere" the member
  -- may hold is the configured allowance — at allowance 1 the count
  -- test below IS the historical `exists` test, unchanged.
  if (
    select count(*) from public.reservations r
    where r.member_id = v_res.member_id
      and r.id <> v_res.id
      and r.status = 'checked_in'
      and r.ends_at > public.business_now(v_res.workspace_id) and not r.rented and not v_res.rented
  ) >= public.member_simultaneous_allowance(v_res.member_id) then
    -- the client pins this substring
    raise exception 'already checked in elsewhere' using errcode = 'DKK20';
  end if;

  perform public.assert_workspace_open(v_res.workspace_id, public.business_now(v_res.workspace_id), public.business_now(v_res.workspace_id) + interval '1 minute');
  update public.reservations
    set status = 'checked_in', checked_in_at = public.business_now(v_res.workspace_id)
    where id = p_reservation_id;
end;
$function$
