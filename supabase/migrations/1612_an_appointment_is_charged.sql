-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (an app of the last release counts and settles the attended and the missed appointments with the control it has for
-- classes; an appointment cancelled late is counted there too, and the list that settles it is a name that app does not read)
--
-- An appointment is charged.
--
-- An appointment without a paid deposit never became anything to collect: it was left out of the places that are still to
-- be settled. Now it owes its agreed price, by the same way as the place of a class, when
--   * it was attended;
--   * nobody came, and the rule it was booked under says that an absence costs something;
--   * the person cancelled it after the free cancellation, and that rule says that this costs something.
-- An appointment that is only booked owes nothing yet, and one the business cancelled owes nothing. A deposit that is
-- held, paid and not decided, applied or kept leaves nothing open here: its own way collects the rest. A deposit that was
-- given back leaves the price open. A class and a course owe what they owed before. So does an appointment that began before
-- 1 January 2027 in the time zone of its business: it is not charged by this way, and the month says of it what it said.
--
-- The invoice of an absence or of a late cancellation says so, in the language of the paper.
--
-- Two questions are answered before a person presses: what an appointment costs, with its deposit and until when that is
-- due (appointment_terms_v1), and what a cancellation does to the money (session_cancel_terms_v1). Both read the rules the
-- booking and the cancellation follow, and write nothing. No row of a business is written by this file.

-- a definition with the one place a pattern finds replaced; null when the pattern does not find exactly one place
create or replace function pg_temp.place_replace(p_def text, p_pattern text, p_new text) returns text language plpgsql as $fn$
begin
  if (select count(*) from regexp_matches(p_def, p_pattern, 'gi')) is distinct from 1 then return null; end if;
  return regexp_replace(p_def, p_pattern, p_new, 'i');
end;
$fn$;
revoke execute on function pg_temp.place_replace(text, text, text) from public, anon;

create or replace function public.session_booking_rule_costs(p_booking_id uuid, p_rule text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce((select r.rules ->> p_rule
                     from public.session_bookings b
                     join public.sessions s on s.workspace_id = b.workspace_id and s.id = b.session_id
                     join public.session_rule_versions r
                       on r.workspace_id = b.workspace_id and r.service_id = s.service_id and r.version = b.rule_version
                    where b.id = p_booking_id), 'credit') <> 'nothing';
$function$;
revoke execute on function public.session_booking_rule_costs(uuid, text) from public, anon, authenticated;
comment on function public.session_booking_rule_costs(uuid, text) is
  'Whether the rule a place was booked under (late_cost or no_show_cost) makes it cost something; without a rule it does.';

-- The first day whose appointments are charged by this way. Those before it were settled by other means, and nobody can tell
-- from the rows which of them were. It is one day for every server, written here and not kept as a setting: a year of books
-- begins there, and a business that moves to another server keeps what it has.
create or replace function public.appointment_charged_from()
 RETURNS date
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
  select date '2027-01-01'
$function$;
revoke execute on function public.appointment_charged_from() from public, anon, authenticated;
comment on function public.appointment_charged_from() is
  'The first day whose appointments owe their price once they took place, were missed or were cancelled late. The same on every server, so a business that moves keeps what it has; no setting. Earlier appointments stay as they were.';

-- What a place owes and what its cancellation would make it owe are one decision, so that nobody is told another price before
-- the press than is asked after it.
create or replace function public.session_place_owes(p_booking_id uuid, p_state text, p_late boolean, p_deposit_back boolean)
 RETURNS bigint
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select s.offered_price_minor
    from public.session_bookings b join public.sessions s on s.workspace_id = b.workspace_id and s.id = b.session_id
   where b.id = p_booking_id and s.offered_price_minor > 0
     and case when s.origin = 'appointment' then
           public.business_day(s.workspace_id, s.starts_at) >= public.appointment_charged_from()
           -- only booked, it owes nothing yet; cancelled, only the person's late cancellation may cost
           and (p_state in ('attended', 'no_show')
                or (p_state = 'cancelled' and p_late and public.session_booking_rule_costs(b.id, 'late_cost')))
           -- a deposit collects on its own way, until it is given back
           and not exists (select 1 from public.session_deposits d
                            where d.booking_id = b.id
                              and (d.state = 'held'
                                   or (d.state = 'paid' and case when d.outcome is null then not p_deposit_back
                                                                 else d.outcome <> 'returned' end)))
         else p_state in ('booked', 'attended', 'no_show') end
     and public.session_place_paid_by(b.id) is null
     and not exists (select 1 from public.session_enrolments e where e.id = b.enrolment_id and e.price_minor is not null)
     -- the rules the place was booked under say what a no-show costs
     and (p_state <> 'no_show' or public.session_booking_rule_costs(b.id, 'no_show_cost'))
     -- an accepted late check-in gave the session back: the business decided that it costs nothing
     and not exists (select 1 from public.session_entitlement_uses u where u.booking_id = b.id and u.state = 'given_back');
$function$;
revoke execute on function public.session_place_owes(uuid, text, boolean, boolean) from public, anon, authenticated;
comment on function public.session_place_owes(uuid, text, boolean, boolean) is
  'What a place owes in the state p_state, null when nothing. p_late: cancelled by the person after the free cancellation. p_deposit_back: a paid deposit that is not decided yet is given back.';

-- restates 1297
create or replace function public.session_place_open_minor(p_booking_id uuid)
 RETURNS bigint
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select public.session_place_owes(b.id, b.state, coalesce(b.cancelled_late and b.cancelled_side = 'person', false), false)
    from public.session_bookings b where b.id = p_booking_id;
$function$;
revoke execute on function public.session_place_open_minor(uuid) from public, anon, authenticated;
comment on function public.session_place_open_minor(uuid) is
  'What one place still owes, null when nothing: a class from its booking on, an appointment from the day appointment_charged_from names, once it was attended, or missed or cancelled late where its rule makes that cost.';

create or replace function public.unattended_line_label(p_service text, p_late boolean, p_lang text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
  select format(coalesce(
           case when p_late
                then '{"fr": "Annulation tardive : %s", "de": "Späte Absage: %s", "es": "Cancelación tardía: %s",
                       "it": "Cancellazione tardiva: %s"}'::jsonb
                else '{"fr": "Rendez-vous manqué : %s", "de": "Versäumter Termin: %s", "es": "Cita perdida: %s",
                       "it": "Appuntamento mancato: %s"}'::jsonb
           end ->> lower(left(coalesce(btrim(p_lang), 'en'), 2)),
           case when p_late then 'Late cancellation: %s' else 'Missed appointment: %s' end),
         btrim(coalesce(p_service, '')))
$function$;
revoke execute on function public.unattended_line_label(text, boolean, text) from public, anon, authenticated;
comment on function public.unattended_line_label(text, boolean, text) is
  'The invoice line of an appointment that did not take place: missed, or cancelled late, in the language of the paper.';

-- restates 1323
create or replace function public.session_place_invoice(p_workspace_id uuid, p_request_id uuid, p_booking_id uuid)
 RETURNS uuid
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select public.session_service_invoice(p_workspace_id, p_request_id, public.member_record_kept(b.member_id), s.service_id,
                                        case when s.origin = 'appointment' and b.state in ('no_show', 'cancelled')
                                             then public.unattended_line_label(sv.name, b.state = 'cancelled',
                                                    public.document_language_for(p_workspace_id, public.member_record_kept(b.member_id)))
                                             else sv.name end,
                                        s.offered_price_minor, s.currency, s.starts_at)
    from public.session_bookings b join public.sessions s on s.workspace_id = b.workspace_id and s.id = b.session_id
    join public.services sv on sv.workspace_id = s.workspace_id and sv.id = s.service_id
   where b.workspace_id = p_workspace_id and b.id = p_booking_id;
$function$;
revoke execute on function public.session_place_invoice(uuid, uuid, uuid) from public, anon, authenticated;

create or replace function public.session_cancelled_owed(p_workspace_id uuid, p_session_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce((
    select jsonb_build_object('cancelled_owed', jsonb_agg(public.session_place_payment(b.id) || jsonb_build_object(
             'booking_id', b.id, 'member_id', b.member_id, 'person', public.session_person_name(m)) order by b.id))
      from public.session_bookings b
      join public.sessions s on s.workspace_id = b.workspace_id and s.id = b.session_id
      join public.members m on m.id = b.member_id
     where b.workspace_id = p_workspace_id and b.session_id = p_session_id and s.origin = 'appointment'
       and b.state = 'cancelled' and b.cancelled_late and b.cancelled_side = 'person'
       and (b.paid_kind is not null or public.session_place_open_minor(b.id) is not null)
    having count(*) > 0), '{}'::jsonb);
$function$;
revoke execute on function public.session_cancelled_owed(uuid, uuid) from public, anon, authenticated;
comment on function public.session_cancelled_owed(uuid, uuid) is
  'The late cancellation of an appointment that is still to be charged, or was, for the page of its session.';

do $do$
declare
  v_def text;
begin
  -- the appointment cancelled late is a candidate although its session is cancelled with it
  v_def := pg_temp.place_replace(
    pg_get_functiondef('public.session_open_places_v1(uuid)'::regprocedure),
    'b\.state\s+in\s+\(''booked'',\s*''attended'',\s*''no_show''\)\s+and\s+s\.offered_price_minor\s*>\s*0\s+and\s+s\.state\s+in\s+\(''scheduled'',\s*''completed''\)',
    $new$s.offered_price_minor > 0
         and ((b.state in ('booked', 'attended', 'no_show') and s.state in ('scheduled', 'completed'))
              or (b.state = 'cancelled' and b.cancelled_late and s.origin = 'appointment'))$new$);
  if v_def is null then
    raise exception '1612: the places in session_open_places_v1 are not found exactly once' using errcode = 'DKG11';
  end if;
  execute v_def;

  -- an attended appointment is told by what the place owes from the day the charge begins; before it, and while it is only
  -- booked, it keeps the line it had
  v_def := pg_temp.place_replace(
    pg_get_functiondef('public.session_worth_open(uuid)'::regprocedure),
    'b\.state\s+in\s+\(''booked'',\s*''attended''\)\s+and\s+b\.paid_kind\s+is\s+null',
    $new$(b.state = 'booked' or (b.state = 'attended'
               and public.business_day(s.workspace_id, s.starts_at) < public.appointment_charged_from())) and b.paid_kind is null$new$);
  if v_def is null then
    raise exception '1612: the appointments in session_worth_open are not found exactly once' using errcode = 'DKG11';
  end if;
  execute v_def;
end
$do$;
revoke execute on function public.session_open_places_v1(uuid) from public, anon;
revoke execute on function public.session_worth_open(uuid) from public, anon, authenticated;

-- The page of a cancelled appointment opens for whoever settles it, while its late cancellation costs something, and the
-- answer says under `cancelled_owed` what it costs. The rest is the function as every patch before left it.
-- restates 1297
create or replace function public.session_roster_core(p_workspace_id uuid, p_session_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_s public.sessions;
  -- who sees what a place costs and what paid it: whoever manages the billing or the services, never an assistant
  v_money boolean := not public.mcp_is_delegated() and (public.has_permission(p_workspace_id, 'manageBilling')
                                                        or public.has_permission(p_workspace_id, 'manageServices'));
begin
  select * into v_s from public.sessions s where s.workspace_id = p_workspace_id and s.id = p_session_id;
  if v_s.id is null or (v_s.state not in ('scheduled', 'completed')
       and not (v_money and v_s.state = 'cancelled' and public.session_cancelled_owed(p_workspace_id, v_s.id) <> '{}'::jsonb)) then
    perform public.refuse('DKO14', '{"reason": "unknown"}'::jsonb, 'no such session');
  end if;
  return jsonb_build_object(
    'session_id', v_s.id, 'starts_at', v_s.starts_at, 'ends_at', v_s.ends_at, 'state', v_s.state,
    'service', (select sv.name from public.services sv where sv.id = v_s.service_id),
    'practitioner', (select p.display_name from public.session_practitioners p where p.id = v_s.practitioner_id),
    'leaders', public.session_leaders_json(v_s.id),
    'room', (select r.name from public.session_rooms r where r.id = v_s.room_id),
    'capacity', v_s.capacity,
    'closes_at', v_s.ends_at + public.session_setting_minutes(p_workspace_id, 'sessions.attendance_close_minutes'),
    'places', coalesce((
      select jsonb_agg(jsonb_build_object(
               'booking_id', b.id, 'member_id', b.member_id,
               'person', public.session_person_name(m),
               'state', b.state, 'checked_in_at', b.checked_in_at, 'checked_in_via', b.checked_in_via)
             || case when v_money then public.session_place_payment(b.id) else '{}'::jsonb end
             order by public.session_person_name(m), b.id)
        from public.session_bookings b join public.members m on m.id = b.member_id
       where b.workspace_id = p_workspace_id and b.session_id = v_s.id
         and b.state in ('booked', 'held', 'attended', 'no_show')), '[]'::jsonb))
    || case when v_money then public.session_course_owed(p_workspace_id, v_s.id) || public.session_cancelled_owed(p_workspace_id, v_s.id) else '{}'::jsonb end;
end;
$function$;
revoke execute on function public.session_roster_core(uuid, uuid) from public, anon, authenticated;

create or replace function public.appointment_terms_v1(p_workspace_id uuid, p_service_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_sv public.services;
  v_minutes int;
  v_deposit bigint;
begin
  if not public.feature_effective(p_workspace_id, 'sessionAppointments') or public.mcp_is_delegated()
     or not exists (select 1 from public.members m where m.workspace_id = p_workspace_id and m.user_id = auth.uid()
                                                     and m.status = 'active') then
    perform public.refuse('DKN01', null, 'reading the terms of an appointment is not allowed');
  end if;
  select t.duration_minutes into v_minutes from public.session_appointment_times(p_workspace_id, p_service_id) t;
  if v_minutes is null then
    perform public.refuse('DKO08', '{"reason": "not_bookable"}'::jsonb, 'this service is not booked as an appointment');
  end if;
  select * into v_sv from public.services s where s.workspace_id = p_workspace_id and s.id = p_service_id;
  -- the deposit as the booking computes it; none where the booking could not invoice one
  v_deposit := case when public.deposit_invoice_supported(p_workspace_id) then
    round(coalesce(v_sv.price_cents, 0) * coalesce(v_sv.session_deposit_percent,
      (public.setting_value(p_workspace_id, 'sessions.appointment_deposit_percent') #>> '{}')::int, 0) / 100.0)::bigint else 0 end;
  return jsonb_build_object(
    'duration_minutes', v_minutes, 'price_minor', v_sv.price_cents,
    'currency', (select w.currency_code from public.workspaces w where w.id = p_workspace_id),
    'vat_included', public.workspace_charges_vat(p_workspace_id),
    'deposit_minor', v_deposit,
    'hold_until', case when v_deposit > 0 then public.business_now(p_workspace_id) + make_interval(mins =>
                    (public.setting_value(p_workspace_id, 'sessions.appointment_hold_minutes') #>> '{}')::int) end,
    'arrhes', public.deposit_is_arrhes(p_workspace_id));
end;
$function$;
revoke execute on function public.appointment_terms_v1(uuid, uuid) from public, anon;
grant execute on function public.appointment_terms_v1(uuid, uuid) to authenticated;
comment on function public.appointment_terms_v1(uuid, uuid) is
  'What an appointment costs if it is booked now, its deposit and until when that would be due, for an active member. Writes nothing.';

create or replace function public.session_cancel_terms_v1(p_workspace_id uuid, p_booking_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_b public.session_bookings;
  v_s public.sessions;
  v_d public.session_deposits;
  v_late boolean;
  v_costs boolean;
  v_kept boolean;
begin
  if not public.feature_effective(p_workspace_id, 'sessions') or public.mcp_is_delegated()
     or not exists (select 1 from public.members m where m.workspace_id = p_workspace_id and m.user_id = auth.uid()
                                                     and m.status = 'active') then
    perform public.refuse('DKN01', null, 'reading the terms of a cancellation is not allowed');
  end if;
  select * into v_b from public.session_bookings b
   where b.workspace_id = p_workspace_id and b.id = p_booking_id and b.state <> 'cancelled';
  if v_b.id is null or not public.session_may_act_for(p_workspace_id, v_b.member_id) then
    perform public.refuse('DKO09', '{"reason": "unknown"}'::jsonb, 'no such booking');
  end if;
  select * into v_s from public.sessions s where s.workspace_id = p_workspace_id and s.id = v_b.session_id;
  select * into v_d from public.session_deposits d
   where d.booking_id = v_b.id and d.state = 'paid' and d.outcome is null and v_s.origin = 'appointment';
  -- late as the cancellation decides it: the person's side, past the free cancellation
  v_late := public.session_cancel_side(p_workspace_id, v_b.member_id) = 'person' and v_b.state = 'booked'
            and v_b.cancel_deadline is not null and public.business_now(p_workspace_id) > v_b.cancel_deadline;
  v_costs := v_late and public.session_booking_rule_costs(v_b.id, 'late_cost');
  v_kept := v_d.id is not null and v_costs and public.deposit_kept_treatment(p_workspace_id) <> 'returned';
  return jsonb_build_object('late', v_late, 'cancel_deadline', v_b.cancel_deadline,
    'deposit_minor', v_d.amount_minor, 'deposit_kept', v_kept,
    'arrhes', v_d.id is not null and public.deposit_is_arrhes(p_workspace_id),
    -- asked of the same decision as after the cancellation; once it has begun a person cancels nothing any more
    'charged_minor', case when v_s.starts_at > public.business_now(p_workspace_id)
                          then public.session_place_owes(v_b.id, 'cancelled', v_late, not v_kept) end,
    'currency', coalesce(v_d.currency, v_s.currency));
end;
$function$;
revoke execute on function public.session_cancel_terms_v1(uuid, uuid) from public, anon;
grant execute on function public.session_cancel_terms_v1(uuid, uuid) to authenticated;
comment on function public.session_cancel_terms_v1(uuid, uuid) is
  'What cancelling a booking now does to the money: its paid deposit given back or kept, or the price that may be charged. Writes nothing.';

select public.set_deskilo_schema_version(1612);
