-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (the first goal of the setup guide gets one more key; an app of the last release does not read it)
--
-- The setup says whether the first thing the business wants to do can really be done.
--
--   * setup_goal_ready_v1(business, goal): "ready"; "missing" with the first piece that is missing and the step of the
--     setup that repairs it; or "unknown", when the check itself failed. An unknown is never a yes.
--   * setup_goal_missing_steps: the one list of the pieces that can be missing, each with its step. A customer has none:
--     no step of the setup enters one. The app holds its own list equal to it by a test.
--   * One check for each goal, asked of what the action itself asks. Nothing is tried out: no booking, no draft and no
--     number is made and taken back. Where a refusal stands only inside a function that writes, the check names it.
--   * setup_first_goal (and with it workspace_setup_status and the assistants' get_setup_status) carries the answer as "can",
--     null once the goal has happened.
--   * setup_goal_next_step: while the goal has not happened, the step that repairs the missing piece comes first.
-- Refusals: DKN01 without manageConfiguration, in the words of workspace_setup_status; DKG11 for a goal that does not
-- exist or whose function is off.

-- every piece that can be missing, with the step of the setup that repairs it
create or replace function public.setup_goal_missing_steps()
returns jsonb language sql immutable set search_path = public as $fn$
  select '{
    "no_class": "session_timetable",
    "class_full": "session_timetable",
    "no_teacher": "session_practitioners",
    "no_room": "session_rooms",
    "no_service": "session_services",
    "nobody_offers": "session_practitioners",
    "no_hours": "session_practitioners",
    "nothing_free": "session_practitioners",
    "no_place": "places",
    "no_open_day": "hours",
    "no_price": "pricing",
    "no_fee": "pricing",
    "nobody_on_fee": "invite",
    "no_identity": "legal_identity",
    "no_vat": "legal_identity",
    "no_customer": null
  }'::jsonb
$fn$;
revoke execute on function public.setup_goal_missing_steps() from public, anon, authenticated;

-- what is missing before a class can be booked, null when one can: the classes inside their booking window, as
-- session_book_core judges them (scheduled, open, not closed, with a price of its own once it left its course). Every
-- class is as far as the first piece it lacks; the class that is furthest answers for the business.
create or replace function public.setup_goal_class_missing(p_workspace_id uuid)
returns text language plpgsql stable security definer set search_path = public as $fn$
declare
  v_best int := 0;
  v_rank int;
begin
  for v_rank in
    select case when public.session_places_taken(s.id) >= s.capacity then 1
                when not exists (select 1 from public.session_practitioners p
                                  where p.id = s.practitioner_id and p.retired_at is null) then 2
                when sv.delivery is distinct from 'online'
                     and not exists (select 1 from public.session_rooms r where r.id = s.room_id and r.retired_at is null) then 3
                else 4 end
      from public.services sv
     cross join lateral (select public.session_booking_rules(p_workspace_id, sv.id) as v offset 0) rules
      join public.sessions s on s.workspace_id = sv.workspace_id and s.service_id = sv.id
     where sv.workspace_id = p_workspace_id and s.state = 'scheduled' and s.origin <> 'appointment'
       and now() >= s.starts_at - make_interval(days => (rules.v ->> 'opens_days')::int)
       and now() < s.starts_at - make_interval(mins => (rules.v ->> 'closes_minutes')::int)
       and not (s.left_course_booked and s.course_series_id is null and s.offered_price_minor is null
                and coalesce(sv.price_cents, 0) > 0)
  loop
    v_best := greatest(v_best, v_rank);
    exit when v_best = 4;
  end loop;
  return (array['no_class', 'class_full', 'no_teacher', 'no_room', null])[v_best + 1];
end;
$fn$;
revoke execute on function public.setup_goal_class_missing(uuid) from public, anon, authenticated;

-- what is missing before an appointment can be booked, null when one can: the service that is furthest answers. The free
-- time itself is asked of session_next_free_times, which the booking page asks. A room is asked for as
-- session_service_places does: without one no time is ever free, and the hours would be blamed for it.
create or replace function public.setup_goal_appointment_missing(p_workspace_id uuid)
returns text language plpgsql stable security definer set search_path = public as $fn$
declare
  v_best int := 0;
  v_rank int;
  s record;
begin
  for s in
    select sv.id, sv.delivery, sv.room_kind,
           array(select p.id from public.session_practitioner_services ps
                   join public.session_practitioners p on p.id = ps.practitioner_id and p.retired_at is null
                  where ps.service_id = sv.id and p.workspace_id = p_workspace_id) as people
      from public.services sv
     where sv.workspace_id = p_workspace_id and sv.offered_as = 'appointment' and sv.active and sv.duration_minutes is not null
  loop
    v_rank := case
      when cardinality(s.people) = 0 then 1
      when not exists (select 1 from public.session_practitioner_hours h where h.practitioner_id = any (s.people) and h.available)
           and not exists (select 1 from public.session_practitioner_engagements e
                             join public.session_practitioner_engagement_hours eh on eh.engagement_id = e.id
                            where e.practitioner_id = any (s.people)) then 2
      when s.delivery is distinct from 'online'
           and not exists (select 1 from public.session_rooms r
                            where r.workspace_id = p_workspace_id and r.retired_at is null
                              and (s.room_kind is null or lower(btrim(r.kind)) = lower(btrim(s.room_kind)))) then 3
      when jsonb_array_length(public.session_next_free_times(p_workspace_id, s.id, null, now(), 1)) = 0 then 4
      else 5 end;
    v_best := greatest(v_best, v_rank);
    exit when v_best = 5;
  end loop;
  return (array['no_service', 'nobody_offers', 'no_hours', 'no_room', 'nothing_free', null])[v_best + 1];
end;
$fn$;
revoke execute on function public.setup_goal_appointment_missing(uuid) from public, anon, authenticated;

-- whether one place is free from [p_from] to [p_to]: a seat with the slot [p_slot] of its own (null: the business's), or
-- a space booked as a whole. The free ones are found in one read; assert_place_free, which the booking asks, has the
-- last word. A class held on the place is judged as reservation_shared_room_guard does.
create or replace function public.setup_goal_place_free(p_workspace_id uuid, p_slot int, p_from timestamptz, p_to timestamptz)
returns boolean language plpgsql stable security definer set search_path = public as $fn$
declare
  v_whole boolean := p_slot is null and public.level_booking_enabled(p_workspace_id);
  c record;
begin
  for c in
    with busy as (
      select r.seat_id, r.desk_id, r.office_id, r.level_id from public.reservations r
       where r.workspace_id = p_workspace_id and r.status in ('reserved', 'checked_in')
         and tstzrange(r.starts_at, r.ends_at) && tstzrange(p_from, p_to))
    select 'seat' as kind, s.id from public.seats s
      join public.desks d on d.id = s.desk_id join public.offices o on o.id = d.office_id
     where s.workspace_id = p_workspace_id and s.slot_minutes is not distinct from p_slot
       and public.resource_kind_enabled(p_workspace_id, s.resource_kind)
       and not ((s.blocked_from is not null or s.blocked_to is not null)
                and tstzrange(coalesce(s.blocked_from, '-infinity'), coalesce(s.blocked_to, 'infinity')) && tstzrange(p_from, p_to))
       and not exists (select 1 from busy b where b.seat_id = s.id or b.desk_id = d.id or b.office_id = o.id or b.level_id = o.level_id)
    union all
    select 'desk', d.id from public.desks d
     where v_whole and d.workspace_id = p_workspace_id and d.bookable_as_whole and not exists (select 1 from busy b where b.desk_id = d.id)
    union all
    select 'office', o.id from public.offices o
     where v_whole and o.workspace_id = p_workspace_id and o.bookable_as_whole and not exists (select 1 from busy b where b.office_id = o.id)
    union all
    select 'level', l.id from public.levels l
     where v_whole and l.workspace_id = p_workspace_id and l.bookable_as_whole and not public.level_has_conflict(l.id, p_from, p_to)
  loop
    begin
      perform public.assert_place_free(case when c.kind = 'seat' then c.id end, case when c.kind = 'desk' then c.id end,
        case when c.kind = 'office' then c.id end, p_from, p_to);
      if not exists (select 1 from public.sessions x join public.session_rooms rm on rm.id = x.room_id
                      where x.workspace_id = p_workspace_id and rm.place_id is not null and public.session_state_occupies(x.state)
                        and x.occupied && tstzrange(p_from, p_to) and public.places_meet(c.kind, c.id, rm.place_kind, rm.place_id))
         and not exists (select 1 from public.session_room_reservations x join public.session_rooms rm on rm.id = x.room_id
                          where x.workspace_id = p_workspace_id and rm.place_id is not null and x.state in ('requested', 'reserved')
                            and x.occupied && tstzrange(p_from, p_to) and public.places_meet(c.kind, c.id, rm.place_kind, rm.place_id)) then
        return true;
      end if;
    exception when sqlstate 'DKK07' or sqlstate 'DKK26' then
      null; -- this one is taken, the next one is asked
    end;
  end loop;
  return false;
end;
$fn$;
revoke execute on function public.setup_goal_place_free(uuid, int, timestamptz, timestamptz) from public, anon, authenticated;

-- what is missing before a place can be booked, null when one can: day after day, as far ahead as the booking rules
-- allow, until a place is free. The times tried are the working day, its halves and the hours on the grid of the slot;
-- enforce_booking_rules, which every booking asks, says which of them may be booked, so a time tried in vain is refused
-- there and never becomes a yes. What a person may do (their quota, the places hidden from them) is not asked: it is
-- theirs, not the business's. A price is missing only where the business charges (Money is on) and has none.
create or replace function public.setup_goal_place_missing(p_workspace_id uuid)
returns text language plpgsql stable security definer set search_path = public as $fn$
declare
  v_rules jsonb;
  v_zone text;
  v_today date;
  v_day date;
  v_open boolean := false;
  v_free boolean := false;
  v_start int;
  v_half int;
  v_end int;
  v_from timestamptz;
  v_to timestamptz;
  t record;
begin
  if not exists (select 1 from public.seats s where s.workspace_id = p_workspace_id
                    and public.resource_kind_enabled(p_workspace_id, s.resource_kind))
     and not (public.level_booking_enabled(p_workspace_id)
              and (exists (select 1 from public.desks d where d.workspace_id = p_workspace_id and d.bookable_as_whole)
                   or exists (select 1 from public.offices o where o.workspace_id = p_workspace_id and o.bookable_as_whole)
                   or exists (select 1 from public.levels l where l.workspace_id = p_workspace_id and l.bookable_as_whole))) then
    return 'no_place';
  end if;
  select w.booking_rules, coalesce(nullif(w.timezone, ''), 'UTC') into v_rules, v_zone
    from public.workspaces w where w.id = p_workspace_id;
  v_start := coalesce((v_rules ->> 'work_start_minutes')::int, 480);
  v_half := coalesce((v_rules ->> 'half_boundary_minutes')::int, 720);
  v_end := coalesce((v_rules ->> 'work_end_minutes')::int, 1020);
  if not (v_start >= 0 and v_start < v_half and v_half < v_end and v_end <= 1440) then
    v_start := 480; v_half := 720; v_end := 1020;
  end if;
  v_today := (now() at time zone v_zone)::date;
  v_day := v_today;
  while not v_free and v_day <= v_today + coalesce((v_rules ->> 'advance_horizon_days')::int, 90) loop
    for t in
      with slots as (
        -- one seat stands for all with its slot: the rules read nothing else of it
        select null::int as slot, null::uuid as seat
        union all
        (select distinct on (s.slot_minutes) s.slot_minutes, s.id from public.seats s
          where s.workspace_id = p_workspace_id and s.slot_minutes is not null order by s.slot_minutes, s.id)
      ), sizes as (
        select x.slot, x.seat, g.grid,
               greatest(1, ceil(greatest(coalesce((v_rules ->> 'min_duration_minutes')::int, 30),
                 least(60, coalesce((v_rules ->> 'max_duration_minutes')::int, 1440)))::numeric / g.grid))::int * g.grid as size
          from slots x
         cross join lateral (select coalesce(x.slot, nullif(regexp_replace(coalesce(v_rules ->> 'granularity', ''), '\D+', '', 'g'), '')::int, 60) as grid) g
      )
      select z.slot, z.seat, m.from_minute, m.to_minute from sizes z
       cross join lateral (
         select v_start, v_end, 0 union all select v_start, v_half, 1 union all select v_half, v_end, 1
         union all select a, a + z.size, 2
           from generate_series(ceil(v_start::numeric / z.grid)::int * z.grid, v_end - z.size, z.size) a) m(from_minute, to_minute, rank)
       order by m.rank, z.slot nulls first, m.from_minute
    loop
      v_from := (v_day + make_interval(mins => t.from_minute)) at time zone v_zone;
      v_to := (v_day + make_interval(mins => t.to_minute)) at time zone v_zone;
      continue when v_to <= now();
      begin
        perform public.enforce_booking_rules(p_workspace_id, v_from, v_to, false, t.seat);
        v_open := true;
        v_free := public.setup_goal_place_free(p_workspace_id, t.slot, v_from, v_to);
      exception
        when sqlstate 'DKK02' or sqlstate 'DKK03' or sqlstate 'DKK04' or sqlstate 'DKK05' or sqlstate 'DKK06' or sqlstate 'DKK08'
          or sqlstate 'DKK09' or sqlstate 'DKK10' or sqlstate 'DKK11' or sqlstate 'DKK13' then null; -- not a time to book
        when sqlstate 'DKK01' then exit; -- closed that day, whatever the hour
      end;
      exit when v_free;
    end loop;
    v_day := v_day + 1;
  end loop;
  return case when not v_open then 'no_open_day' when not v_free then 'no_place'
              when public.feature_effective(p_workspace_id, 'moneyTab') and not public.setup_price_stored(p_workspace_id) then 'no_price' end;
end;
$fn$;
revoke execute on function public.setup_goal_place_missing(uuid) from public, anon, authenticated;

-- what the invoice to [p_member_id] lacks, null when it can be issued; null for the member asks for the seller alone.
-- invoice_essentials_missing decides, on the parties create_invoice and standalone_invoice_issue_core hand it: the seller
-- is built here as there (the test issues the invoice after a yes), the buyer is standalone_invoice_buyer's. The amount is one no country treats as a small, simplified invoice, so every detail is asked.
create or replace function public.setup_goal_invoice_missing(p_workspace_id uuid, p_member_id uuid)
returns text language plpgsql stable security definer set search_path = public as $fn$
declare
  w public.workspaces;
  v_site public.sites;
  v_own boolean;
  v_placed boolean;
  v_parties jsonb;
  v_regime text;
  v_registered boolean;
  v_lacks text[];
begin
  select * into w from public.workspaces where id = p_workspace_id;
  v_site := public.document_site_for_member(p_member_id);
  v_own := v_site.id is not null and not v_site.is_default;
  v_placed := v_own and (v_site.street <> '' or v_site.city <> '');
  v_regime := coalesce(w.vat_regime, 'not_subject');
  v_registered := v_regime = 'vat_registered';
  v_parties := jsonb_build_object('seller', jsonb_build_object(
      'site_id', v_site.id,
      'street', case when v_placed then v_site.street else coalesce(nullif(w.street, ''), coalesce(w.address, '')) end,
      'city', case when v_placed then v_site.city else coalesce(w.city, '') end,
      'postal_code', case when v_placed then v_site.postal_code else coalesce(w.postal_code, '') end,
      'country', case when v_own and v_site.country_code <> '' then v_site.country_code else w.country_code end,
      'vat_id', case when v_own and v_site.vat_id <> '' then v_site.vat_id else coalesce(w.vat_id, '') end,
      'legal_id', case when v_own and v_site.legal_id <> '' then v_site.legal_id else coalesce(w.legal_id, '') end,
      'vat_regime', v_regime,
      'tax_exemption_reason', case when v_own and v_site.tax_exemption_reason <> '' then v_site.tax_exemption_reason
                                   else coalesce(w.tax_exemption_reason, '') end),
    'buyer', case when p_member_id is null then '{}'::jsonb else public.standalone_invoice_buyer(p_workspace_id, p_member_id) end);
  v_lacks := public.invoice_essentials_missing(p_workspace_id, p_member_id, v_parties, jsonb_build_array(jsonb_build_object(
    'gross_cents', 100000000, 'net_cents', 100000000, 'vat_cents', case when v_registered then 1 else 0 end,
    'percent', case when v_registered then 1 else 0 end,
    'category', case when v_registered then 'S'
                     else public.vat_zero_category(p_workspace_id, v_regime, public.workspace_today(p_workspace_id)) end)));
  return case
    when exists (select 1 from unnest(v_lacks) l where (l like 'seller%' and l <> 'seller_regime_unconfirmed')
                                                    or l = 'territory_outside_vat') then 'no_identity'
    when exists (select 1 from unnest(v_lacks) l where l not like 'buyer%' and l <> 'vat_treatment_unreviewed') then 'no_vat'
    when p_member_id is not null and cardinality(v_lacks) > 0 then 'no_customer' end;
end;
$fn$;
revoke execute on function public.setup_goal_invoice_missing(uuid, uuid) from public, anon, authenticated;

-- what is missing before a customer or a member can be invoiced, null when one can. The owner is nobody's customer here,
-- and a sample record is none either.
create or replace function public.setup_goal_customer_missing(p_workspace_id uuid)
returns text language plpgsql stable security definer set search_path = public as $fn$
declare
  v_missing text := public.setup_goal_invoice_missing(p_workspace_id, null);
  v_member uuid;
begin
  if v_missing is not null then return v_missing; end if;
  for v_member in
    select m.id from public.members m
     where m.workspace_id = p_workspace_id and not m.is_owner and public.billing_customer_ok(p_workspace_id, m.id)
       and not public.is_sample_record('members', m.id)
     order by m.status = 'customer' desc, m.joined_at
  loop
    if public.setup_goal_invoice_missing(p_workspace_id, v_member) is null then return null; end if;
  end loop;
  return 'no_customer';
end;
$fn$;
revoke execute on function public.setup_goal_customer_missing(uuid) from public, anon, authenticated;

-- what is missing before a membership fee can be invoiced, null when one can: a level with a fee, a member on it, and
-- then the invoice itself, which refuses without the seller's details. The fee of a member is read as member_statement
-- reads it (the band of the member's share, then the member's own price); that function is not asked, for it refuses
-- whoever may not see the members' money.
create or replace function public.setup_goal_fee_missing(p_workspace_id uuid)
returns text language plpgsql stable security definer set search_path = public as $fn$
declare
  v_first date := date_trunc('month', public.workspace_today(p_workspace_id))::date;
  v_deals boolean := public.feature_effective(p_workspace_id, 'priceNegotiations');
  v_member uuid;
  v_missing text := 'nobody_on_fee';
begin
  if not exists (select 1 from public.fee_bands b where b.workspace_id = p_workspace_id and b.fee_cents > 0) then
    return 'no_fee';
  end if;
  for v_member in
    select m.id from public.members m
     cross join lateral (select public.member_pct_in(m.id, v_first, coalesce(m.subscription_pct, 100)) as pct offset 0) share
      join public.fee_bands b on b.workspace_id = m.workspace_id and b.from_pct < share.pct and share.pct <= b.to_pct
      left join public.price_negotiations n on v_deals and n.member_id = m.id and n.status = 'active' and n.valid_from <= v_first
     where m.workspace_id = p_workspace_id and not m.is_owner and not m.is_kiosk
       and coalesce(n.fee_cents, b.fee_cents) > 0 and coalesce(n.discount_percent, 0) < 100
       and public.member_billable_in(m.id, to_char(v_first, 'YYYY-MM'), 'subscription')
       and not public.is_sample_record('members', m.id)
     order by m.joined_at
  loop
    v_missing := public.setup_goal_invoice_missing(p_workspace_id, v_member);
    -- done, or the seller's own details, which are the same for every member
    exit when v_missing is distinct from 'no_customer';
  end loop;
  return v_missing;
end;
$fn$;
revoke execute on function public.setup_goal_fee_missing(uuid) from public, anon, authenticated;

-- whether [p_goal] can be done in this business now, and otherwise the one piece that is missing: the check itself, for
-- the functions that have judged the caller
create or replace function public.setup_goal_ready(p_workspace_id uuid, p_goal text)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_missing text;
begin
  begin
    -- a goal without a check here is a fault and ends as unknown, never as ready
    case p_goal
      when 'class_booking' then v_missing := public.setup_goal_class_missing(p_workspace_id);
      when 'appointment' then v_missing := public.setup_goal_appointment_missing(p_workspace_id);
      when 'place_booking' then v_missing := public.setup_goal_place_missing(p_workspace_id);
      when 'membership_fee' then v_missing := public.setup_goal_fee_missing(p_workspace_id);
      when 'invoice' then v_missing := public.setup_goal_customer_missing(p_workspace_id);
    end case;
  exception
    -- Whole classes by their first name: a fault or a refusal (any DK code) from inside the check. The reader has been
    -- judged before, so the rest of the guide goes on. What stops the whole server, or the time limit, is not caught.
    when plpgsql_error or case_not_found or cardinality_violation or data_exception
      or syntax_error_or_access_rule_violation or sqlstate 'DK000' then
      raise warning 'whether % can be done in % was not checked: % (%)', p_goal, p_workspace_id, sqlerrm, sqlstate;
      return jsonb_build_object('goal', p_goal, 'state', 'unknown', 'missing', null, 'step', null);
  end;
  return jsonb_build_object('goal', p_goal, 'state', case when v_missing is null then 'ready' else 'missing' end,
    'missing', v_missing, 'step', public.setup_goal_missing_steps() -> v_missing);
end;
$fn$;
revoke execute on function public.setup_goal_ready(uuid, text) from public, anon, authenticated;

-- the same answer for whoever configures the business, for one goal whose function is on
create or replace function public.setup_goal_ready_v1(p_workspace_id uuid, p_goal text)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
begin
  if auth.uid() is null or not public.has_permission(p_workspace_id, 'manageConfiguration') then
    raise exception 'only someone who configures this workspace sees how ready it is' using errcode = 'DKN01';
  end if;
  if p_goal is null or not (public.setup_goal_table() -> 'needs' ? p_goal) then
    raise exception 'this goal does not exist' using errcode = 'DKG11', detail = '{"field": "goal", "reason": "unknown"}';
  end if;
  if not public.feature_effective(p_workspace_id, public.setup_goal_table() -> 'needs' ->> p_goal) then
    raise exception 'the function of this goal is off' using errcode = 'DKG11', detail = '{"field": "goal", "reason": "switched_off"}';
  end if;
  return public.setup_goal_ready(p_workspace_id, p_goal);
end;
$fn$;
revoke execute on function public.setup_goal_ready_v1(uuid, text) from public, anon;
grant execute on function public.setup_goal_ready_v1(uuid, text) to authenticated;

-- the first goal of a business with the steps [p_steps]: the first of its kind's order whose function is on and that has
-- a step that applies; null when none is. "can" says whether it can be done now, asked of the one goal that is chosen
-- and only while it has not happened: afterwards it is null, and an old business pays for no check
-- restates 1383
create or replace function public.setup_first_goal(p_workspace_id uuid, p_steps jsonb)
returns jsonb language sql stable security definer set search_path = public as $fn$
  with goals as (
    select g.goal, g.rank, t.v -> 'needs' ->> g.goal as needs,
           (select jsonb_agg(s -> 'step' order by x.i) from jsonb_array_elements_text(t.v -> 'steps' -> g.goal) with ordinality x(id, i)
              join jsonb_array_elements(p_steps) s on s ->> 'step' = x.id and s ->> 'state' <> 'not_applicable') as steps
      from (select public.setup_goal_table() as v) t
     cross join lateral jsonb_array_elements_text(coalesce(t.v -> 'order' -> public.setup_main_kind(p_workspace_id), t.v -> 'usual_order'))
       with ordinality g(goal, rank)
  ), first as materialized (
    select g.goal, g.steps from goals g
     where g.steps is not null and public.feature_effective(p_workspace_id, g.needs) order by g.rank limit 1
  )
  select jsonb_build_object('goal', g.goal, 'steps', g.steps,
           'done', (select count(*) from jsonb_array_elements(p_steps) s where g.steps ? (s ->> 'step') and s ->> 'value' = 'set'),
           'reached', r.reached,
           'can', case when not r.reached then public.setup_goal_ready(p_workspace_id, g.goal) - 'goal' end)
    from first g
   cross join lateral (select public.setup_goal_reached(p_workspace_id, g.goal, p_steps) as reached offset 0) r
$fn$;
revoke execute on function public.setup_first_goal(uuid, jsonb) from public, anon, authenticated;

-- the step that leads to the first goal of the answer [p_status] of the guide: the one that repairs what is missing,
-- then the first of the goal's steps nobody has set yet; or, where that one waits for another, the one it waits for.
-- Null once the goal is reached or nothing is left to do for it; one of the goal's steps set aside for later is left
-- alone. The app's SetupStatus.nextStep follows the same rule.
-- restates 1383
create or replace function public.setup_goal_next_step(p_status jsonb)
returns text language sql stable set search_path = public as $fn$
  with recursive steps as (
    select s, s ->> 'step' as id from jsonb_array_elements(p_status -> 'steps') s
  ), way(goal_rank, id, depth) as (
    (select 0::bigint, steps.id, 0 from steps
      where steps.id = p_status -> 'first_goal' -> 'can' ->> 'step'
        and p_status -> 'first_goal' -> 'can' ->> 'state' = 'missing'
        and not (p_status -> 'first_goal' ->> 'reached')::boolean
     union all
     select x.i, x.id, 0 from jsonb_array_elements_text(p_status -> 'first_goal' -> 'steps') with ordinality x(id, i)
       join steps on steps.id = x.id
      where not (p_status -> 'first_goal' ->> 'reached')::boolean
        and s ->> 'value' is distinct from 'set' and s ->> 'state' <> 'deferred')
    union all
    select way.goal_rank, s -> 'blocked_by' ->> 0, way.depth + 1 from way join steps on steps.id = way.id
     where s ->> 'state' = 'blocked' and way.depth < 40
  )
  select way.id from way join steps on steps.id = way.id
   where s ->> 'state' in ('needs_configuration', 'ready') order by way.goal_rank, way.depth limit 1
$fn$;
revoke execute on function public.setup_goal_next_step(jsonb) from public, anon, authenticated;

-- the assistants' catalogue, generated from contracts/mcp/operations.json: get_setup_status discloses the two new keys
-- restates 1383
create or replace function public.mcp_operation_catalogue()
returns jsonb
language sql
immutable
set search_path = public
as $catalogue$
  select $json${"version":1,"operations":{"list_workspaces":{"rpc":null,"dispatch":false,"authority":"self","permission":null,"features":[],"scope":"discovery","mutation":"read","confirmation":"none","output":["confirmation_id","expires_at","operations","reason","unchanged","workspace_id"],"optional":["name"]},"get_capabilities":{"rpc":null,"dispatch":true,"authority":"member","permission":null,"features":["mcpAccess"],"scope":"workspace","mutation":"read","confirmation":"none","output":["afternoon","booking_periods","confirmation_id","currency","eligible_until","expires_at","from","full_day","granularity","half_boundary","morning","open_weekdays","opening_hours","operation","operations","reason","refused","target_ceiling","time_zone","to","unchanged","work_end","work_start"],"optional":[]},"get_availability":{"rpc":null,"dispatch":true,"authority":"member","permission":null,"features":["mcpAccess"],"scope":"workspace","mutation":"read","confirmation":"none","output":["confirmation_id","desk_id","ends_at","expires_at","free","items","kind","label","level_id","next_cursor","not_checked","observed_at","office_id","reason","seat_id","starts_at","unchanged","window"],"optional":["name"]},"list_my_reservations":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess"],"scope":"own","mutation":"read","confirmation":"none","output":["confirmation_id","desk_id","ends_at","expires_at","items","label","level_id","next_cursor","office_id","reason","reservation_id","seat_id","starts_at","status","unchanged","unreadable"],"optional":[]},"get_place":{"rpc":null,"dispatch":true,"authority":"member","permission":null,"features":["mcpAccess"],"scope":"own","mutation":"read","confirmation":"none","output":["amenities","average","bookable_as_whole","confirmation_id","count","desk_id","expires_at","favorite","image_available","image_requested","kind","label","level_id","mine","office_id","rating","reason","render","reservation_id","seat_id","seats","unchanged"],"optional":["name"]},"list_my_favorites":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","placeFeedback"],"scope":"own","mutation":"read","confirmation":"none","output":["average","confirmation_id","count","expires_at","favorite","items","kind","label","mine","rating","reason","resource_id","unchanged"],"optional":[]},"get_my_statement":{"rpc":"member_statement","dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","moneyTab"],"scope":"own","mutation":"read","confirmation":"none","output":["accessory_supplement_by_rate","accessory_supplement_cents","active","amount_cents","balance_cents","confirmation_id","credits_cents","currency","default_fee_cents","default_overage_fee_cents","desk_supplement_cents","discount_percent","expires_at","extra_half_days","fee_cents","granted_half_days","included_half_days","level_supplement_cents","negotiated","office_supplement_cents","open_days","overage_cents","overage_fee_cents","overage_policy","overage_rate_cents","period","reason","remaining_half_days","subscription_pct","unchanged","used_half_days","valid_from","vat_percent"],"optional":[]},"get_member_statement":{"rpc":"member_statement","dispatch":true,"authority":"permission","permission":"viewFinances","features":["mcpAccess","moneyTab"],"scope":"workspace","mutation":"read","confirmation":"none","output":["accessory_supplement_by_rate","accessory_supplement_cents","active","amount_cents","balance_cents","confirmation_id","credits_cents","currency","default_fee_cents","default_overage_fee_cents","desk_supplement_cents","discount_percent","expires_at","extra_half_days","fee_cents","granted_half_days","included_half_days","level_supplement_cents","member_id","negotiated","office_supplement_cents","open_days","overage_cents","overage_fee_cents","overage_policy","overage_rate_cents","period","reason","remaining_half_days","subscription_pct","unchanged","used_half_days","valid_from","vat_percent"],"optional":[]},"list_my_invoices":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","invoicing"],"scope":"own","mutation":"read","confirmation":"none","output":["confirmation_id","currency","expires_at","invoice_id","issued_at","items","kind","next_cursor","number","period","reason","total_cents","unchanged","voided"],"optional":[]},"create_reservation":{"rpc":"create_reservation_once","dispatch":true,"authority":"self","permission":null,"features":["mcpAccess"],"scope":"own","mutation":"write","confirmation":"none","output":["checked_in_at","checked_out_at","confirmation_id","desk_id","ends_at","expires_at","level_id","office_id","reason","reservation_id","seat_id","starts_at","state_digest","status","unchanged"],"optional":[]},"update_reservation":{"rpc":"update_reservation","dispatch":true,"authority":"self","permission":null,"features":["mcpAccess"],"scope":"own","mutation":"write","confirmation":"none","output":["checked_in_at","checked_out_at","confirmation_id","desk_id","ends_at","expires_at","level_id","office_id","reason","reservation_id","seat_id","starts_at","state_digest","status","unchanged"],"optional":[]},"check_in":{"rpc":"check_in_reservation","dispatch":true,"authority":"self","permission":null,"features":["mcpAccess"],"scope":"own","mutation":"write","confirmation":"none","output":["checked_in_at","checked_out_at","confirmation_id","desk_id","ends_at","expires_at","level_id","office_id","reason","reservation_id","seat_id","starts_at","state_digest","status","unchanged"],"optional":[]},"check_out":{"rpc":"check_out_reservation","dispatch":true,"authority":"self","permission":null,"features":["mcpAccess"],"scope":"own","mutation":"write","confirmation":"none","output":["checked_in_at","checked_out_at","confirmation_id","desk_id","ends_at","expires_at","level_id","office_id","reason","reservation_id","seat_id","starts_at","state_digest","status","unchanged"],"optional":[]},"cancel_reservation":{"rpc":"cancel_reservation","dispatch":true,"authority":"self","permission":null,"features":["mcpAccess"],"scope":"own","mutation":"write","confirmation":"none","output":["checked_in_at","checked_out_at","confirmation_id","desk_id","ends_at","expires_at","level_id","office_id","reason","reservation_id","seat_id","starts_at","state_digest","status","unchanged"],"optional":[]},"set_favorite":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","placeFeedback"],"scope":"own","mutation":"write","confirmation":"none","output":["average","confirmation_id","count","expires_at","favorite","mine","reason","unchanged"],"optional":[]},"rate_place":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","placeFeedback"],"scope":"own","mutation":"write","confirmation":"none","output":["average","confirmation_id","count","expires_at","favorite","mine","reason","unchanged"],"optional":[]},"request_reservation_deletion":{"rpc":"request_reservation_deletion","dispatch":true,"authority":"self","permission":null,"features":["mcpAccess"],"scope":"own","mutation":"request","confirmation":"none","output":["checked_in_at","checked_out_at","confirmation_id","desk_id","ends_at","event_id","expires_at","level_id","office_id","reason","reservation_id","seat_id","starts_at","state_digest","status","unchanged"],"optional":[]},"request_invoice_issue":{"rpc":"request_invoice_issue","dispatch":true,"authority":"permission","permission":"issueInvoices","features":["mcpAccess","invoicing"],"scope":"workspace","mutation":"request","confirmation":"native","output":["confirmation_id","currency","event_id","expires_at","invoice_id","invoice_number","period","reason","total_cents","unchanged","voided"],"optional":[]},"request_invoice_void":{"rpc":"request_invoice_void","dispatch":true,"authority":"permission","permission":"issueInvoices","features":["mcpAccess","invoicing"],"scope":"workspace","mutation":"request","confirmation":"native","output":["confirmation_id","currency","event_id","expires_at","invoice_id","invoice_number","period","reason","total_cents","unchanged","voided"],"optional":[]},"request_refund":{"rpc":"request_refund","dispatch":true,"authority":"permission","permission":"issueInvoices","features":["mcpAccess","invoicing"],"scope":"workspace","mutation":"request","confirmation":"native","output":["confirmation_id","currency","event_id","expires_at","invoice_id","invoice_number","period","reason","total_cents","unchanged","voided"],"optional":[]},"request_member_status_change":{"rpc":"request_member_status_change","dispatch":true,"authority":"permission","permission":"manageMembers","features":["mcpAccess"],"scope":"workspace","mutation":"request","confirmation":"native","output":["confirmation_id","event_id","expires_at","member_id","member_status","reason","subscription_pct","unchanged"],"optional":[]},"request_subscription_change":{"rpc":"request_subscription_change","dispatch":true,"authority":"permission","permission":"manageMembers","features":["mcpAccess"],"scope":"workspace","mutation":"request","confirmation":"native","output":["confirmation_id","event_id","expires_at","member_id","member_status","reason","subscription_pct","unchanged"],"optional":[]},"list_member_term_changes":{"rpc":null,"dispatch":true,"authority":"member","permission":null,"features":["mcpAccess"],"scope":"workspace","mutation":"read","confirmation":"none","output":["applied_on","change_id","confirmation_id","effective_on","expires_at","group_id","items","kind","member_id","reason","state","to_pct","to_status","unchanged"],"optional":[]},"schedule_member_share_change":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageMembers","features":["mcpAccess"],"scope":"workspace","mutation":"request","confirmation":"native","output":["change_id","confirmation_id","effective_on","event_id","expires_at","member_id","member_status","reason","replayed","state","subscription_pct","unchanged"],"optional":[]},"schedule_member_pause":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageMembers","features":["mcpAccess"],"scope":"workspace","mutation":"request","confirmation":"native","output":["bookings_in_free_months","change_id","confirmation_id","due","event_id","expires_at","first_free","member_id","member_status","reason","replayed","state","subscription_pct","unchanged"],"optional":[]},"cancel_member_term_change":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageMembers","features":["mcpAccess"],"scope":"workspace","mutation":"write","confirmation":"native","output":["cancelled","change_id","confirmation_id","expires_at","member_id","member_status","reason","subscription_pct","unchanged"],"optional":[]},"list_pending_validations":{"rpc":null,"dispatch":true,"authority":"member","permission":null,"features":["mcpAccess"],"scope":"own","mutation":"read","confirmation":"none","output":["confirmation_id","event_id","expires_at","items","mine","next_cursor","reason","requested_at","type","unchanged"],"optional":[]},"get_validation":{"rpc":null,"dispatch":true,"authority":"member","permission":null,"features":["mcpAccess"],"scope":"own","mutation":"read","confirmation":"none","output":["can_respond","confirmation_id","decisions","event_id","expires_at","reason","requested_at","status","type","unchanged"],"optional":[]},"respond_to_validation":{"rpc":"respond_to_event","dispatch":true,"authority":"member","permission":null,"features":["mcpAccess"],"scope":"workspace","mutation":"decision","confirmation":"native","output":["confirmation_id","decision_recorded","effect_applied","event_id","event_status","expires_at","reason","unchanged"],"optional":[]},"get_setup_status":{"rpc":"workspace_setup_status","dispatch":true,"authority":"permission","permission":"manageConfiguration","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"read","confirmation":"none","output":["actor","applies","assistant","blocked_by","can","confirmation_id","done","estimate_minutes","expires_at","first_goal","goal","group","level","levels","manual","milestone","milestones","missing","next_milestone","next_step","process","reached","ready","reason","required","route","state","step","steps","unchanged","value"],"optional":[]},"list_setup_levels":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageConfiguration","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"read","confirmation":"none","output":["addition","additions","confirmation_id","current","current_additions","expires_at","features","for_places","level","levels","needs","or_feature","preset","presets","process","processes","reason","state","unchanged"],"optional":[]},"explain_setup_step":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageConfiguration","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"read","confirmation":"none","output":["actor","assistant","blocked_by","confirmation_id","depends_on","estimate_minutes","expires_at","feature","group","manual","milestone","reason","required","route","state","step","steps","takes_credentials","unchanged","unlocks"],"optional":[]},"preview_setup_levels":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageConfiguration","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"read","confirmation":"none","output":["addition","changes","confirmation_id","expires_at","feature","from","gaps","level","needs","process","ready_to_apply","reason","switch_off","switch_on","to","unchanged"],"optional":[]},"apply_setup_levels":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageConfiguration","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"write","confirmation":"native","output":["changes","confirmation_id","expires_at","from","level","levels","process","reason","switch_off","switch_on","to","unchanged"],"optional":[]},"mark_setup_step":{"rpc":"acknowledge_setup_step","dispatch":true,"authority":"permission","permission":"manageConfiguration","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"write","confirmation":"native","output":["confirmation_id","expires_at","marked","reason","state","step","unchanged"],"optional":[]},"set_workspace_basics":{"rpc":null,"dispatch":true,"authority":"permission","permission":"workspaceSettings","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"write","confirmation":"native","output":["changes","confirmation_id","expires_at","field","from","reason","to","unchanged"],"optional":[]},"set_member_permissions_preset":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageRoles","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"write","confirmation":"native","output":["changes","confirmation_id","expires_at","field","from","reason","to","unchanged"],"optional":[]},"create_invitations":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageMembers","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"write","confirmation":"native","output":["confirmation_id","expires_at","invitation_id","reason","status","unchanged"],"optional":[]},"set_opening_hours":{"rpc":null,"dispatch":true,"authority":"permission","permission":"workspaceSettings","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"write","confirmation":"native","output":["changes","confirmation_id","expires_at","field","from","reason","to","unchanged"],"optional":[]},"add_closure_days":{"rpc":null,"dispatch":true,"authority":"permission","permission":"workspaceSettings","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"write","confirmation":"native","output":["confirmation_id","day","days","expires_at","reason","unchanged"],"optional":[]},"set_number_sequence":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageBilling","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"write","confirmation":"native","output":["changes","confirmation_id","expires_at","field","from","journal","preview","reason","to","unchanged"],"optional":[]},"create_membership_plan":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageBilling","features":["mcpAccess","moneyTab"],"scope":"workspace","mutation":"write","confirmation":"native","output":["confirmation_id","created","expires_at","percent","reason","unchanged"],"optional":[]},"set_payment_instructions":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageIntegrations","features":["mcpAccess","moneyTab"],"scope":"workspace","mutation":"write","confirmation":"native","output":["changed","confirmation_id","expires_at","reason","unchanged"],"optional":[]},"list_sessions":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","sessions"],"scope":"own","mutation":"read","confirmation":"none","output":["capacity","confirmation_id","ends_at","expires_at","items","reason","service","session_id","starts_at","taken","unchanged","waiting"],"optional":[]},"book_session":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","sessions"],"scope":"own","mutation":"write","confirmation":"none","output":["booking_id","cancel_deadline","confirmation_id","expires_at","reason","replayed","state","unchanged","waiting_position"],"optional":[]},"cancel_session_booking":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","sessions"],"scope":"own","mutation":"write","confirmation":"none","output":["booking_id","confirmation_id","expires_at","late","reason","replayed","state","unchanged"],"optional":[]},"list_my_session_bookings":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","sessions"],"scope":"own","mutation":"read","confirmation":"none","output":["booking_id","cancel_deadline","confirmation_id","ends_at","expires_at","items","reason","service","session_id","starts_at","state","unchanged","waiting_position"],"optional":[]},"list_my_session_holdings":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","sessionPasses"],"scope":"own","mutation":"read","confirmation":"none","output":["confirmation_id","expires_at","holding_id","items","kind","product","reason","sessions_left","state","unchanged","valid_from","valid_until"],"optional":[]},"book_appointment":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","sessionAppointments"],"scope":"own","mutation":"write","confirmation":"none","output":["booking_id","cancel_deadline","confirmation_id","duration_minutes","ends_at","expires_at","held_until","next","practitioner_id","reason","replayed","service","service_id","services","starts_at","state","unchanged"],"optional":[]},"list_roster_sessions":{"rpc":null,"dispatch":true,"authority":"permission","permission":"viewRoster","features":["mcpAccess","sessions"],"scope":"workspace","mutation":"read","confirmation":"none","output":["attended","booked","capacity","confirmation_id","ends_at","expires_at","items","reason","room","service","session_id","starts_at","state","unchanged"],"optional":[]},"get_session_roster":{"rpc":null,"dispatch":true,"authority":"permission","permission":"viewRoster","features":["mcpAccess","sessions"],"scope":"workspace","mutation":"read","confirmation":"none","output":["booking_id","capacity","checked_in_at","checked_in_via","closes_at","confirmation_id","ends_at","expires_at","member_id","places","reason","room","service","session_id","starts_at","state","unchanged"],"optional":["name"]},"check_in_participant":{"rpc":null,"dispatch":true,"authority":"permission","permission":"checkInSessions","features":["mcpAccess","sessions"],"scope":"workspace","mutation":"write","confirmation":"none","output":["booking_id","checked_in_at","confirmation_id","expires_at","reason","replayed","state","unchanged"],"optional":[]},"mark_not_come":{"rpc":null,"dispatch":true,"authority":"permission","permission":"checkInSessions","features":["mcpAccess","sessions"],"scope":"workspace","mutation":"write","confirmation":"none","output":["booking_id","confirmation_id","expires_at","reason","replayed","state","unchanged"],"optional":[]},"add_walk_in":{"rpc":null,"dispatch":true,"authority":"permission","permission":"checkInSessions","features":["mcpAccess","sessions"],"scope":"workspace","mutation":"write","confirmation":"none","output":["booking_id","checked_in_at","confirmation_id","expires_at","member_id","reason","replayed","state","unchanged"],"optional":["name"]},"find_clients":{"rpc":null,"dispatch":true,"authority":"member","permission":null,"features":["mcpAccess","sessions"],"scope":"workspace","mutation":"read","confirmation":"none","output":["confirmation_id","expires_at","items","last_with_me","member_id","reason","unchanged"],"optional":["name"]},"book_appointment_for_client":{"rpc":null,"dispatch":true,"authority":"member","permission":null,"features":["mcpAccess","sessionAppointments"],"scope":"workspace","mutation":"write","confirmation":"none","output":["booking_id","cancel_deadline","confirmation_id","ends_at","expires_at","held_until","member_id","next","reason","replayed","starts_at","state","unchanged"],"optional":["name"]},"create_client":{"rpc":null,"dispatch":true,"authority":"member","permission":null,"features":["mcpAccess","sessions"],"scope":"workspace","mutation":"write","confirmation":"native","output":["confirmation_id","created","expires_at","member_id","reason","unchanged"],"optional":["name"]},"request_to_join_session":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","sessionRequests"],"scope":"own","mutation":"write","confirmation":"none","output":["confirmation_id","expires_at","hours","join_request_id","lapses_at","reason","replayed","state","unchanged"],"optional":[]},"withdraw_join_request":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","sessionRequests"],"scope":"own","mutation":"write","confirmation":"none","output":["confirmation_id","expires_at","join_request_id","reason","replayed","state","unchanged"],"optional":[]},"reserve_room":{"rpc":null,"dispatch":true,"authority":"member","permission":null,"features":["mcpAccess","sessionRoomReservations"],"scope":"own","mutation":"write","confirmation":"native","output":["by","confirmation_id","days","ends_at","expires_at","from","max","minutes","pending","purpose","reason","replayed","reservation_id","room","starts_at","state","unchanged","until"],"optional":[]}}}$json$::jsonb
$catalogue$;
revoke execute on function public.mcp_operation_catalogue() from public, anon;
grant execute on function public.mcp_operation_catalogue() to authenticated;

notify pgrst, 'reload schema';
select public.set_deskilo_schema_version(1420);
