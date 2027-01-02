-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (two indexes, two new reads, two actions named by their booking alone, cores with the person as an argument, and released reads that
--  answer more: the same date is in the calendar and in the lists or in none of them; four keys more on a booking, two on a class)
--
-- What the Me space reads, said once for each question.
--
--   * me_own_members: the person's own memberships, whatever their state, and that state. A booking or a class belongs to the
--     person, also after they left; what a business shows its members needs a membership that stands.
--   * me_class_members: the same for classes, where a guest without an account at the business counts as well. The person calls
--     off what they hold there in each of these cases; until now the released function refused it.
--   * me_calendar_page, me_bookings_page and me_classes_page start from these few rows, so do the calendar address and "busy". Starting
--     from every booking of every business instead takes seconds as soon as an installation holds a hundred thousand of them.
--   * reservation_check_in_opens_at says when somebody may check in to a place. check_in_reservation and the list ask it, and
--     no device judges it by its own clock.
--   * my_businesses_v1: what Me shows of the person's businesses and which doors it may offer there, instead of the rows of
--     workspaces and members and of rules of its own about switches and rights.
--   * my_booking_invoice_v1: the invoice a booking's rent stands on already, so that Me reads neither charges nor invoices as rows.
--   * my_waiting_v1 refuses where nobody is signed in, instead of answering that nothing waits.

create function public.me_own_members(p_me uuid)
returns table (id uuid, workspace_id uuid, status text)
language sql stable security definer rows 5 set search_path to 'public' as $$
  select m.id, m.workspace_id, m.status from public.members m where m.user_id = p_me and not m.is_kiosk
$$;

-- as whom the person holds places in classes: their memberships, and their guest card at a business they do not belong to. None at a
-- business that switched its classes off
create function public.me_class_members(p_me uuid)
returns table (id uuid, workspace_id uuid, status text)
language sql stable security definer rows 5 set search_path to 'public' as $$
  select x.id, x.workspace_id, x.status
    from (select o.id, o.workspace_id, o.status from public.me_own_members(p_me) o
          union all
          select g.member_id, g.workspace_id, 'guest' from public.class_guest_keys g
           where g.account_id = p_me and g.member_id = public.class_guest_of(g.workspace_id, p_me)) x
   where public.feature_effective(x.workspace_id, 'sessions')
$$;
create index session_bookings_member on public.session_bookings (member_id);
create index class_guest_keys_account on public.class_guest_keys (account_id);

-- when somebody may check in to a place: from the start of that day where places are booked by the day or the hour, else a few
-- minutes before
create function public.reservation_check_in_opens_at(p_workspace uuid, p_starts_at timestamptz)
returns timestamptz language sql stable security definer set search_path to 'public' as $$
  select case when w.booking_rules ->> 'granularity' in ('half_day', 'full_day', 'hours')
              then least(date_trunc('day', p_starts_at at time zone w.timezone) at time zone w.timezone, x.early) else x.early end
    from public.workspaces w
   cross join lateral (select p_starts_at - greatest(
           make_interval(mins => (public.setting_value(p_workspace, 'booking.check_in_leeway_minutes') #>> '{}')::int),
           case when w.booking_rules ->> 'granularity' in ('minutes_5', 'minutes_15', 'minutes_30', 'minutes_60')
                then make_interval(mins => split_part(w.booking_rules ->> 'granularity', '_', 2)::int) else make_interval() end) as early) x
   where w.id = p_workspace
$$;

-- a released function is changed at one place of its text: that place has to be there, and once only
create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text) returns text language plpgsql as $f$
begin
  if p_def is null or (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then return null; end if;
  return replace(p_def, p_old, p_new);
end;
$f$;
revoke execute on function pg_temp.anchor_replace(text, text, text) from public, anon;

-- restates 0119 from its snapshot, which holds the patches of 0227 and 0739: when the check-in opens is asked instead of worked out
CREATE OR REPLACE FUNCTION public.check_in_reservation(p_reservation_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_res public.reservations;
  v_own boolean;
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

  -- Presence window (0077 → #573): one rule for the list of bookings and for the door.
  if public.business_now(v_res.workspace_id) < public.reservation_check_in_opens_at(v_res.workspace_id, v_res.starts_at) then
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
$function$;
revoke execute on function public.check_in_reservation(uuid) from public, anon;

-- ===== the calendar: a booked place or class is the person's, also as a guest or after leaving =====
-- "member" says whether the business opens for the person: while the membership stands, also paused (is_member_of)
do $patch$
declare v text := pg_get_functiondef('public.me_calendar_page(uuid, timestamptz, timestamptz, timestamptz, text, integer)'::regprocedure);
begin
  v := pg_temp.anchor_replace(v, $a$select 'booking'::text as kind, r.id, r.workspace_id, true as member,$a$,
    $b$select 'booking'::text as kind, r.id, r.workspace_id, own.status in ('active', 'paused') as member,$b$);
  v := pg_temp.anchor_replace(v, $a$from public.reservations r join mine on mine.id = r.member_id$a$,
    $b$from public.me_own_members(p_me) own join public.reservations r on r.member_id = own.id$b$);
  v := pg_temp.anchor_replace(v, $a$select 'class', b.id, s.workspace_id, mine.id is not null, s.starts_at, s.ends_at, coalesce(sv.name, ''), b.state, null, null, null
      from public.session_bookings b left join mine on mine.id = b.member_id
      left join public.class_guest_keys g on g.member_id=b.member_id and g.account_id=p_me
        and g.member_id=public.class_guest_of(g.workspace_id,p_me)$a$,
    $b$select 'class', b.id, s.workspace_id, own.status in ('active', 'paused'), s.starts_at, s.ends_at, coalesce(sv.name, ''), b.state, null, null, null
      from public.me_class_members(p_me) own join public.session_bookings b on b.member_id = own.id$b$);
  v := pg_temp.anchor_replace(v, $a$where (mine.id is not null or g.account_id is not null) and b.state <> 'cancelled'$a$,
    $b$where b.state <> 'cancelled'$b$);
  if v is null then raise exception 'me_calendar_page is not as expected' using errcode = 'P0001'; end if;
  execute v;
end
$patch$;

-- ===== the booked places =====
create function public.me_bookings_page(p_me uuid, p_from timestamptz, p_to timestamptz, p_workspace_id uuid, p_direction text,
  p_after_start timestamptz, p_after_id uuid)
returns jsonb language plpgsql stable security definer set search_path to 'public' as $function$
declare
  v_page_size constant int := (public.setting_value(null::uuid, 'personal.reservation_page_size') #>> '{}')::int;
  v_max_days constant int := (public.setting_value(null::uuid, 'personal.reservation_max_window_days') #>> '{}')::int;
  v_to constant timestamptz := coalesce(p_to, p_from + make_interval(days => (public.setting_value(null::uuid, 'personal.reservation_window_days') #>> '{}')::int));
  v_asc constant boolean := p_direction = 'asc';
  v_rows jsonb;
  v_more boolean;
begin
  if p_from is null or p_direction is null or p_direction not in ('asc', 'desc') or (p_after_start is null) <> (p_after_id is null) then
    raise exception 'a window has a start, a direction asc or desc, and a cursor names both its start and its id'
      using errcode = 'DKN02', detail = 'bookings_page';
  end if;
  if v_to <= p_from or v_to - p_from > make_interval(days => v_max_days) then
    raise exception 'the window ends after it starts and spans at most % days', v_max_days
      using errcode = 'DKN02', detail = 'bookings_window';
  end if;
  select coalesce(jsonb_agg(to_jsonb(p) order by case when v_asc then p.starts_at end, case when v_asc then p.id end,
                                                 case when not v_asc then p.starts_at end desc, case when not v_asc then p.id end desc), '[]'::jsonb)
    into v_rows
    from (select r.id, r.workspace_id, w.name as workspace_name, w.timezone, own.status in ('active', 'paused') as member,
                 case when r.seat_id is not null then 'seat' when r.desk_id is not null then 'desk' when r.office_id is not null then 'office' else 'level' end as place_kind,
                 coalesce(r.seat_id, r.desk_id, r.office_id, r.level_id) as place_id,
                 coalesce(nullif(s.name, ''), nullif(d.name, ''), o.name, l.name, r.space_label, '') as place_label,
                 r.starts_at, r.ends_at, r.status, r.checked_in_at, r.checked_out_at, r.rented, c.opens_at as check_in_opens_at,
                 coalesce(public.business_now(r.workspace_id) >= c.opens_at and public.business_now(r.workspace_id) < r.ends_at, false) as can_check_in,
                 -- somebody at the business still decides about it: approving it, or a change of it
                 exists (select 1 from public.events e where e.workspace_id = r.workspace_id and e.status = 'pending' and e.reservation_id = r.id) as decision_pending
            from public.me_own_members(p_me) own
            join public.reservations r on r.member_id = own.id and r.workspace_id = own.workspace_id
            join public.workspaces w on w.id = r.workspace_id
            left join public.seats s on s.id = r.seat_id
            left join public.desks d on d.id = r.desk_id
            left join public.offices o on o.id = r.office_id
            left join public.levels l on l.id = r.level_id
           -- while the membership stands, also paused. A business's settings are read for nobody else, so check_in_reservation refuses them
           cross join lateral (select case when own.status in ('active', 'paused') and r.status = 'reserved' then public.reservation_check_in_opens_at(r.workspace_id, r.starts_at) end as opens_at) c
           where (p_workspace_id is null or r.workspace_id = p_workspace_id) and r.starts_at < v_to and r.ends_at > p_from
             and (p_after_start is null or case when v_asc then (r.starts_at, r.id) > (p_after_start, p_after_id) else (r.starts_at, r.id) < (p_after_start, p_after_id) end)
           order by case when v_asc then r.starts_at end, case when v_asc then r.id end, case when not v_asc then r.starts_at end desc, case when not v_asc then r.id end desc
           limit v_page_size + 1) p;
  -- one row past the page says there is more; it is not returned
  v_more := jsonb_array_length(v_rows) > v_page_size;
  if v_more then v_rows := v_rows - v_page_size; end if;
  return jsonb_build_object('schema_version', 1, 'items', v_rows, 'has_more', v_more, 'next', case when v_more then
    jsonb_build_object('after_start', v_rows -> (v_page_size - 1) -> 'starts_at', 'after_id', v_rows -> (v_page_size - 1) -> 'id') end);
end;
$function$;
-- restates 0561
create or replace function public.my_reservations_page_v1(p_from timestamptz, p_to timestamptz default null, p_workspace_id uuid default null,
  p_direction text default 'asc', p_after_start timestamptz default null, p_after_id uuid default null)
returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare v_me constant uuid := auth.uid();
begin
  if v_me is null or public.mcp_is_delegated() then
    raise exception 'personal read unavailable' using errcode = 'DKN01', detail = 'own_session';
  end if;
  return public.me_bookings_page(v_me, p_from, p_to, p_workspace_id, p_direction, p_after_start, p_after_id);
end;
$$;

-- ===== the booked classes: the released read becomes the core, the guard stays in front =====
do $patch$
declare
  v_def text := pg_get_functiondef('public.my_sessions_page_v1(timestamptz, timestamptz, uuid, text, timestamptz, uuid)'::regprocedure);
  v_pairs constant text[] := array[
    $a$public.my_sessions_page_v1(p_from timestamp with time zone,$a$, $b$public.me_classes_page(p_me uuid, p_from timestamp with time zone,$b$,
    $a$  if auth.uid() is null then
    raise exception 'sign in to read your sessions' using errcode = 'DKN01', detail = 'not_signed_in';
  end if;
  if public.mcp_is_delegated() then
    raise exception 'an assistant does not read the person''s sessions' using errcode = 'DKN01', detail = 'assistant';
  end if;
$a$, '',
    $a$select b.id, b.workspace_id, w.name as workspace_name, b.session_id, b.member_id,$a$,
    $b$select b.id, b.workspace_id, w.name as workspace_name, w.timezone, own.status in ('active', 'paused') as member, b.session_id, b.member_id,$b$,
    $a$from public.session_bookings b
        join public.members m on m.id = b.member_id and m.workspace_id = b.workspace_id$a$,
    $b$from public.me_class_members(p_me) own
        join public.session_bookings b on b.member_id = own.id and b.workspace_id = own.workspace_id$b$,
    $a$where m.user_id = auth.uid()
         and public.feature_effective(b.workspace_id, 'sessions')
         and $a$, $b$where $b$,
    -- everybody but an active member checks in at the door: session_check_in_me_v1 says so
    $a$(s.state = 'scheduled' and b.state in ('booked', 'held')$a$, $b$case when own.status = 'active' then (s.state = 'scheduled' and b.state in ('booked', 'held')$b$,
    $a$and public.business_now(s.workspace_id) <= s.ends_at)$a$,
    $b$and public.business_now(s.workspace_id) <= s.ends_at) else false end$b$];
begin
  for i in 1..array_length(v_pairs, 1) by 2 loop
    v_def := pg_temp.anchor_replace(v_def, v_pairs[i], v_pairs[i + 1]);
    if v_def is null then raise exception 'my_sessions_page_v1 is not as expected: %', left(v_pairs[i], 60) using errcode = 'P0001'; end if;
  end loop;
  execute v_def;
end
$patch$;
-- restates 1339
create or replace function public.my_sessions_page_v1(p_from timestamptz, p_to timestamptz default null, p_workspace_id uuid default null,
  p_direction text default 'asc', p_after_start timestamptz default null, p_after_id uuid default null)
returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
begin
  if auth.uid() is null then
    raise exception 'sign in to read your sessions' using errcode = 'DKN01', detail = 'not_signed_in';
  end if;
  if public.mcp_is_delegated() then
    raise exception 'an assistant does not read the person''s sessions' using errcode = 'DKN01', detail = 'assistant';
  end if;
  return public.me_classes_page(auth.uid(), p_from, p_to, p_workspace_id, p_direction, p_after_start, p_after_id);
end;
$$;

-- the released button of these rows calls this function: it takes back the person's own place as a guest, while paused or after
-- leaving too. The rules of the class and of its deadline stay
do $patch$
declare v text := pg_get_functiondef('public.cancel_session_booking(uuid, uuid, uuid)'::regprocedure);
begin
  v := pg_temp.anchor_replace(v, $a$not public.session_may_act_for(p_workspace_id, v_member)$a$,
    $b$not (public.session_may_act_for(p_workspace_id, v_member)
      or (not public.mcp_is_delegated() and exists (select 1 from public.me_class_members(auth.uid()) own where own.id = v_member)))$b$);
  if v is null then raise exception 'cancel_session_booking is not as expected' using errcode = 'P0001'; end if;
  execute v;
end
$patch$;

-- a class booked at any business is called off or checked in to by its booking alone: only the person's own, and one of somebody
-- else is answered as one that does not exist
create function public.me_class_booked_at(p_me uuid, p_booking uuid) returns uuid language sql stable security definer set search_path to 'public' as $$
  select b.workspace_id from public.me_class_members(p_me) own join public.session_bookings b on b.member_id = own.id where b.id = p_booking
$$;
create function public.cancel_my_class_v1(p_request_id uuid, p_booking_id uuid) returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare v_workspace constant uuid := public.me_class_booked_at(auth.uid(), p_booking_id);
begin
  if v_workspace is null then
    perform public.refuse('DKO09', '{"reason": "unknown"}'::jsonb, 'no such booking');
  end if;
  return public.cancel_session_booking(v_workspace, p_request_id, p_booking_id);
end;
$$;
create function public.check_in_my_class_v1(p_request_id uuid, p_booking_id uuid) returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare v_workspace constant uuid := public.me_class_booked_at(auth.uid(), p_booking_id);
begin
  if v_workspace is null then
    perform public.refuse('DKO14', '{"reason": "unknown"}'::jsonb, 'no such booking');
  end if;
  return public.session_check_in_me_v1(v_workspace, p_request_id, p_booking_id);
end;
$$;

-- ===== the invoice the rent of a booking stands on =====
create function public.me_booking_invoice(p_reservation uuid) returns text language sql stable security definer set search_path to 'public' as $$
  select i.number from public.reservation_charges ch join public.invoices i on i.id = ch.invoice_id where ch.reservation_id = p_reservation order by ch.id limit 1
$$;
create function public.my_booking_invoice_v1(p_reservation_id uuid) returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
begin
  perform public.mcp_require_native();
  if not exists (select 1 from public.me_own_members(auth.uid()) own join public.reservations r on r.member_id = own.id where r.id = p_reservation_id) then
    perform public.refuse('DKN04', '{"reason": "booking"}'::jsonb, 'no such booking of yours');
  end if;
  return jsonb_build_object('invoice', public.me_booking_invoice(p_reservation_id));
end;
$$;

-- ===== the person's businesses, with what Me shows of them and nothing else =====
create function public.my_businesses_v1()
returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
begin
  perform public.mcp_require_native();
  return jsonb_build_object('items', coalesce((
    select jsonb_agg(jsonb_build_object(
        -- test_side as my_business_capacities_v1 says it: a business to try things in, with a real one beside it or alone
        'id', w.id, 'network_id', w.network_id, 'name', w.name, 'pair_id', w.pair_id, 'test_side', w.environment = 'dev',
        'country', w.country_code, 'currency', upper(w.currency_code), 'timezone', w.timezone, 'house_id', w.organisation_id,
        'kind', (select v.value #>> '{}' from public.setting_values v
                  where v.workspace_id = w.id and v.key = 'business.kind' and v.scope = 'workspace' and v.valid_to is null),
        -- its icon: letters and colour for everybody here, and when its picture changed for whoever may load it, a member. Its
        -- pattern where it has its own look switched on, as on its own pages
        'look', jsonb_strip_nulls(jsonb_build_object('symbol_text', w.branding -> 'symbol_text', 'symbol_color', w.branding -> 'symbol_color',
            'seed_color', w.branding -> 'seed_color',
            'emblem', case when m.status in ('active', 'paused') then (select o.updated_at from storage.objects o
                       where o.bucket_id = 'floor-plans' and o.name = w.id::text || '/brand/emblem.png') end,
            'pattern', case when public.feature_effective(w.id, 'workspaceBranding') then w.branding -> 'pattern' end)),
        'member', m.id, 'status', m.status, 'role', case when m.is_owner then 'owner' when m.is_admin then 'admin' else 'member' end,
        -- what Me may offer this person at this business
        'doors', case when m.status = 'active' then (select coalesce(jsonb_agg(d.door order by d.n), '[]'::jsonb) from (values
            (1, 'attention', public.feature_effective(w.id, 'decisionSurface')),
            (2, 'absences', public.feature_effective(w.id, 'memberAbsences')),
            (3, 'own_rooms', public.feature_effective(w.id, 'sessionRoomReservations') and public.has_permission(w.id, 'reserveRooms')),
            (4, 'own_fees', public.feature_effective(w.id, 'sessions') and public.feature_effective(w.id, 'sessionFreelanceFees') and exists (
                  select 1 from public.session_fee_statements t join public.session_fee_lines l on l.statement_id = t.id
                   where t.workspace_id = w.id and t.state = 'confirmed' and l.member_id = m.id)),
            (5, 'export', public.feature_effective(w.id, 'memberDataExport')),
            (6, 'task_recorder', public.feature_effective(w.id, 'taskRecorder')),
            (7, 'holdings', public.feature_effective(w.id, 'sessions') and public.feature_effective(w.id, 'sessionPasses')),
            -- the figures of the business: as business_receivables_summary_v1, supplier_balances_v1 and member_reimbursements_summary_v1 ask
            (8, 'business_money', (public.has_permission(w.id, 'viewFinances') and public.feature_effective(w.id, 'invoicing'))
                  or ((public.has_permission(w.id, 'viewFinances') or public.has_permission(w.id, 'managePurchases')) and public.feature_effective(w.id, 'purchases'))))
            d(n, door, is_open) where d.is_open) else '[]'::jsonb end,
        -- how many of its people a message does not reach, for who manages them
        'without_account', case when m.status = 'active' and public.has_permission(w.id, 'manageMembers') then (select count(*) from public.members x
            where x.workspace_id = w.id and x.user_id is null and x.status = 'active' and not x.is_kiosk and not x.one_time) else 0 end)
        order by lower(w.name), w.environment = 'dev', w.id)
      from public.members m join public.workspaces w on w.id = m.workspace_id
     -- a business the person left, or that refused them, is theirs no longer. A row that still stands there names it itself
     where m.user_id = auth.uid() and not m.is_kiosk and m.status in ('active', 'paused', 'pending')), '[]'::jsonb),
    -- whoever answers for this installation gets two more doors in Me
    'operator', exists (select 1 from public.platform_admins a where a.user_id = auth.uid())
             or exists (select 1 from public.instance_delegates d where d.user_id = auth.uid() and d.status = 'active'));
end;
$$;

-- ===== nobody signed in is not "nothing waits" =====
do $patch$
declare v text := pg_get_functiondef('public.my_waiting_v1()'::regprocedure);
begin
  v := pg_temp.anchor_replace(v, $a$  if auth.uid() is null then
    return '[]'::jsonb;
  end if;
  if public.mcp_is_delegated() then
    return '[]'::jsonb;
  end if;$a$,
    $b$  if auth.uid() is null then
    perform public.refuse('DKN01', '{"reason": "not_signed_in"}'::jsonb, 'sign in to read what waits for you');
  end if;
  if public.mcp_is_delegated() then
    perform public.refuse('DKN01', '{"reason": "assistant"}'::jsonb, 'an assistant does not read what waits for the person');
  end if;$b$);
  if v is null then raise exception 'my_waiting_v1 is not as expected' using errcode = 'P0001'; end if;
  execute v;
end
$patch$;

-- ===== who may call what =====
revoke execute on function public.me_own_members(uuid) from public, anon, authenticated;
revoke execute on function public.me_class_members(uuid) from public, anon, authenticated;
revoke execute on function public.me_class_booked_at(uuid, uuid) from public, anon, authenticated;
revoke execute on function public.me_booking_invoice(uuid) from public, anon, authenticated;
revoke execute on function public.reservation_check_in_opens_at(uuid, timestamptz) from public, anon, authenticated;
revoke execute on function public.me_bookings_page(uuid, timestamptz, timestamptz, uuid, text, timestamptz, uuid) from public, anon, authenticated;
revoke execute on function public.me_classes_page(uuid, timestamptz, timestamptz, uuid, text, timestamptz, uuid) from public, anon, authenticated;
revoke execute on function public.my_businesses_v1() from public, anon;
grant execute on function public.my_businesses_v1() to authenticated;
revoke execute on function public.my_booking_invoice_v1(uuid) from public, anon;
grant execute on function public.my_booking_invoice_v1(uuid) to authenticated;
revoke execute on function public.cancel_my_class_v1(uuid, uuid) from public, anon;
grant execute on function public.cancel_my_class_v1(uuid, uuid) to authenticated;
revoke execute on function public.check_in_my_class_v1(uuid, uuid) from public, anon;
grant execute on function public.check_in_my_class_v1(uuid, uuid) to authenticated;
-- the released ones keep theirs
revoke execute on function public.my_reservations_page_v1(timestamptz, timestamptz, uuid, text, timestamptz, uuid) from public, anon;
grant execute on function public.my_reservations_page_v1(timestamptz, timestamptz, uuid, text, timestamptz, uuid) to authenticated;
revoke execute on function public.my_sessions_page_v1(timestamptz, timestamptz, uuid, text, timestamptz, uuid) from public, anon;
grant execute on function public.my_sessions_page_v1(timestamptz, timestamptz, uuid, text, timestamptz, uuid) to authenticated;

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1598);
