-- SPDX-License-Identifier: AGPL-3.0-or-later
-- A practitioner hires a room for their own work (session_room_hire). Its price is the practitioner's own rate, else the
-- room's, else that of the place the room is; it is frozen with the reservation, quoted again by a move with the earlier
-- quote kept, and no later rate changes it. Without a price, a billing customer or a service nothing is reserved. One use
-- is owed once: when it is over, or the share when its practitioner cancels after the deadline; nothing in time, by the
-- business, for the business's sessions, for an employee, or for a request never approved. A month is invoiced once, one
-- line per reservation; one reservation can be invoiced at once, and a lost answer names the invoice there is. The price is
-- read by its practitioner and with viewFinances, by nobody else; nothing of another business is used or read. With the
-- feature off a room is reserved, moved and cancelled as before. Two closings at once: scripts/session_room_hire_race.sh.
-- Rolled back.
begin;
select plan(100);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00009541' || lpad(n::text, 4, '0'))::uuid;
$$;
create function pg_temp.run_as(n int, p_sql text, p_client text default null) returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', (jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')
    || case when p_client is null then '{}'::jsonb else jsonb_build_object('client_id', p_client) end)::text, true);
  execute 'set local role authenticated';
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics d = pg_exception_detail;
    v := 'ERR ' || sqlstate || coalesce(' ' || nullif(d, ''), '');
  end;
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  return coalesce(v, 'null');
end $f$;
-- the fields [k] (comma-separated) of an answer, or the refusal's code and the same fields of its detail
create function pg_temp.f(p text, k text) returns text language sql immutable as $f$
  select case when p like '{%' then (select string_agg(coalesce(p::jsonb ->> n, '-'), ':' order by o)
                                       from unnest(string_to_array(k, ',')) with ordinality t(n, o))
              when p like 'ERR % {%' then split_part(p, ' ', 2) || (select string_agg(' ' || v.value, '' order by o)
                 from unnest(string_to_array('reason,' || k, ',')) with ordinality t(n, o),
                      lateral (select substr(p, position('{' in p))::jsonb ->> n as value) v where v.value is not null)
              else p end
$f$;
-- wall time [p_time] of the business, [p_day] days from today
create function pg_temp.at(p_day int, p_time text) returns timestamptz language sql stable as $f$
  select ((now() at time zone 'Europe/Paris')::date + p_day + p_time::time) at time zone 'Europe/Paris'
$f$;
create function pg_temp.reserve(p_user int, p_req int, p_room int, p_purpose text, p_day int, p_from text, p_to text,
                                p_practitioner int default null, p_note text default null, p_client text default null)
returns text language sql as $f$
  select pg_temp.run_as(p_user, format('select public.reserve_session_room_once(%L, %L, %L, %L, %L, %L, %L, %L)::text',
    pg_temp.u(101), pg_temp.u(p_req), pg_temp.u(p_room), p_purpose, pg_temp.at(p_day, p_from), pg_temp.at(p_day, p_to),
    case when p_practitioner is null then null else pg_temp.u(p_practitioner) end, p_note), p_client)
$f$;
-- the reservation the request [p_req] made
create function pg_temp.rid(p_req int) returns uuid language sql as $f$
  select (outcome ->> 'reservation_id')::uuid from public.session_requests where request_id = pg_temp.u(p_req)
$f$;
create function pg_temp.cancel(p_user int, p_req int, p_of int, p_client text default null) returns text language sql as $f$
  select pg_temp.run_as(p_user, format('select public.cancel_session_room_reservation_v1(%L, %L, %L)::text',
    pg_temp.u(101), pg_temp.u(p_req), pg_temp.rid(p_of)), p_client)
$f$;
create function pg_temp.move(p_user int, p_req int, p_of int, p_day int, p_from text, p_to text, p_room int default null,
                             p_client text default null) returns text language sql as $f$
  select pg_temp.run_as(p_user, format('select public.move_session_room_reservation_v1(%L, %L, %L, %L, %L, %L)::text',
    pg_temp.u(101), pg_temp.u(p_req), pg_temp.rid(p_of), pg_temp.at(p_day, p_from), pg_temp.at(p_day, p_to),
    pg_temp.u(p_room)), p_client)
$f$;
create function pg_temp.act_as(n int, p_client text default null) returns void language plpgsql as $f$
begin
  perform set_config('request.jwt.claims', jsonb_strip_nulls(jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated',
    'amr', jsonb_build_array(jsonb_build_object('method', 'oauth')), 'client_id', p_client))::text, true);
end $f$;
-- the assistant of person [p_who] asks for room [p_room]: status:reason, and the fields [k] of the answer
create function pg_temp.ask(p_who int, p_req int, p_room text, p_purpose text, p_day int, p_from text, p_to text, k text default null)
returns text language plpgsql as $f$
declare v jsonb;
begin
  perform pg_temp.act_as(p_who, 'claude-test');
  v := public.mcp_execute_v1(public.installation_id(), pg_temp.u(101), 'reserve_room', jsonb_build_object(
    'workspace_id', pg_temp.u(101), 'room', p_room, 'purpose', p_purpose, 'starts_at', pg_temp.at(p_day, p_from),
    'ends_at', pg_temp.at(p_day, p_to)), pg_temp.u(p_req));
  perform set_config('request.jwt.claims', '', true);
  return (v ->> 'status') || ':' || coalesce(v #>> '{data,reason}', v #>> '{error,code}', '')
         || case when k is null then '' else ' ' || pg_temp.f((v -> 'data')::text, k) end;
end $f$;
-- person [p_who] confirms in the app what their assistant asked under request [p_req]
create function pg_temp.confirm(p_who int, p_req int) returns text language plpgsql as $f$
declare v text;
begin
  perform pg_temp.act_as(p_who);
  v := public.mcp_confirm_action((select c.id from public.mcp_action_confirmations c where c.request_id = pg_temp.u(p_req)), true) ->> 'status';
  perform set_config('request.jwt.claims', '', true);
  return v;
end $f$;
-- person [p_who] answers the approval asked under request [p_req], and what they read of its decision
create function pg_temp.answer(p_who int, p_req int, p_accept boolean) returns text language sql as $f$
  select pg_temp.run_as(p_who, format('select public.respond_to_event(%L, %L)::text',
    (select e.id from public.events e where e.payload ->> 'request_id' = pg_temp.u(p_req)::text), p_accept))
$f$;
create function pg_temp.state_of(p_req int) returns text language sql as $f$
  select state || coalesce(' ' || state_reason, '') from public.session_room_reservations where id = pg_temp.rid(p_req)
$f$;
-- person [p_user] prices room [p_room] by the hour, for everyone or for one practitioner; null takes the price away
create function pg_temp.rate(p_user int, p_room int, p_minor int, p_practitioner int default null, p_ws int default 101)
returns text language sql as $f$
  select pg_temp.run_as(p_user, format('select public.set_price_rule_lines_v1(%L, %L, %L, %L, %L)::text', pg_temp.u(p_ws),
    'session_room', pg_temp.u(p_room),
    case when p_minor is null then '[]' else format('[{"unit": "hour", "price_minor": %s}]', p_minor) end, pg_temp.u(p_practitioner)))
$f$;
create function pg_temp.quote(p_user int, p_room int, p_day int, p_from text, p_to text, p_practitioner int default null)
returns text language sql as $f$
  select pg_temp.f(pg_temp.run_as(p_user, format('select public.session_room_hire_quote_v1(%L, %L, %L, %L, %L)::text',
    pg_temp.u(101), pg_temp.u(p_room), pg_temp.at(p_day, p_from), pg_temp.at(p_day, p_to), pg_temp.u(p_practitioner))),
    'charged,hidden,unit,units,unit_price_minor,amount_minor,currency')
$f$;
-- the prices kept for the reservation of request [p_req], the one in force first
create function pg_temp.prices(p_req int) returns text language sql as $f$
  select coalesce(string_agg(concat_ws(' ', units, unit, unit_price_minor, amount_minor, currency), ', '
                             order by superseded_at desc nulls first), 'none')
    from public.session_room_hires where reservation_id = pg_temp.rid(p_req)
$f$;
-- what is owed for it, and on which invoice total with how many lines
create function pg_temp.owed(p_req int) returns text language sql as $f$
  select coalesce(max(concat_ws(' ', c.kind, c.amount_minor, case when i.id is null then coalesce(c.held_reason, 'open')
                                 else i.total_cents || '/' || jsonb_array_length(i.lines) end)), 'none')
    from public.session_room_hire_charges c left join public.invoices i on i.id = c.invoice_id where c.reservation_id = pg_temp.rid(p_req)
$f$;
-- moves the reservation of [p_req] and its price to start at [p_at], as if it had been made for then; answers the state
create function pg_temp.shift(p_req int, p_at timestamptz) returns text language plpgsql as $f$
begin
  update public.session_room_hires set cancel_until = cancel_until + (p_at - starts_at), starts_at = p_at, ends_at = ends_at + (p_at - starts_at)
   where reservation_id = pg_temp.rid(p_req) and superseded_at is null;
  update public.session_room_reservations set starts_at = p_at, ends_at = ends_at + (p_at - starts_at),
         occupied = tstzrange(p_at - make_interval(mins => buffer_before_minutes),
                              ends_at + (p_at - starts_at) + make_interval(mins => buffer_after_minutes), '[)') where id = pg_temp.rid(p_req);
  return pg_temp.state_of(p_req);
end $f$;
-- a wall time of day [p_day] of last month
create function pg_temp.last_month(p_day int, p_time text) returns timestamptz language sql stable as $f$
  select ((date_trunc('month', now() at time zone 'Europe/Paris') - interval '1 month')::date + p_day - 1 + p_time::time) at time zone 'Europe/Paris'
$f$;
create function pg_temp.bill(p_user int, p_ws int default 101) returns text language sql as $f$
  select pg_temp.run_as(p_user, format('select public.session_room_hire_bill_due(%L)::text', pg_temp.u(p_ws)))
$f$;
create function pg_temp.invoice(p_user int, p_request int, p_req int) returns text language sql as $f$
  select pg_temp.run_as(p_user, format('select public.session_room_hire_invoice_v1(%L, %L, %L)::text', pg_temp.u(101), pg_temp.rid(p_req), pg_temp.u(p_request)))
$f$;
create function pg_temp.read(p_user int, p_req int, p_client text default null) returns text language sql as $f$
  select pg_temp.run_as(p_user, format('select public.session_room_hire_v1(%L, %L)::text', pg_temp.u(101), pg_temp.rid(p_req)), p_client)
$f$;
create function pg_temp.link(p_user int, p_practitioner int, p_member int) returns text language sql as $f$
  select pg_temp.run_as(p_user, format('select public.session_practitioner_billing_customer_set_v1(%L, %L, %L)::text',
    pg_temp.u(101), pg_temp.u(p_practitioner), pg_temp.u(p_member)))
$f$;
create function pg_temp.setting(p_key text, p_value jsonb) returns text language sql as $f$
  select pg_temp.f(pg_temp.run_as(1, format('select public.set_setting(%L, %L, %L, %L)::text', pg_temp.u(101), 'sessions.room_hire_' || p_key, p_value, '')), 'status')
$f$;
-- what administrators may do from now on
create function pg_temp.admins(p_rights jsonb) returns void language sql as $f$
  update public.workspaces set role_permissions = role_permissions || jsonb_build_object('admin', p_rights) where id = pg_temp.u(101)
$f$;
create function pg_temp.switch(p_feature text, p_on boolean) returns void language sql as $f$
  update public.workspaces set feature_flags = feature_flags || jsonb_build_object(p_feature, p_on) where id = pg_temp.u(101)
$f$;
create function pg_temp.reservations() returns bigint language sql as $f$
  select count(*) from public.session_room_reservations where workspace_id = pg_temp.u(101)
$f$;
-- which room the reservation of [p_req] holds, how many days from today and from when
create function pg_temp.held(p_req int) returns text language sql as $f$
  select r.name || ' ' || ((x.starts_at at time zone 'Europe/Paris')::date - (now() at time zone 'Europe/Paris')::date)
         || ' ' || to_char(x.starts_at at time zone 'Europe/Paris', 'HH24:MI')
    from public.session_room_reservations x join public.session_rooms r on r.id = x.room_id where x.id = pg_temp.rid(p_req)
$f$;
grant execute on all functions in schema pg_temp to authenticated;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'hire9541-' || n || '@example.test',
       '', now(), now(), now() from generate_series(1, 7) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, environment, feature_flags, role_permissions,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address)
select pg_temp.u(w), 'Studio Hire ' || w, 'FR', 'EUR', 'Europe/Paris', pg_temp.u(case w when 101 then 1 else 7 end), 'dev',
   '{"mcpAccess": true, "configurableSettings": true, "adminInvoicing": false, "invoicing": true, "standaloneInvoicing": true, "services": true,
     "placeBooking": true, "billingCustomers": true, "spaceRental": true,
     "sessions": true, "sessionRoomReservations": true, "sessionRoomHire": true}',
   '{"member": ["makeReservations", "reserveRooms"], "admin": ["manageServices", "viewRoster"]}',
   'vat_registered', 'FR40303265045', '30326504500014', '4 avenue de Castelnau', 'Pézenas', '34120', '4 avenue de Castelnau, 34120 Pézenas'
  from unnest(array[101, 102]) w;
-- its first invoice waits for no answer about VAT
update public.workspaces set vat_regime_confirmed_at = now() where id = pg_temp.u(101);
-- 201 the owner; 202 Emil and 203 Dalia practise; 204 Mia is an administrator with the rights each case gives her;
-- 206 is Noor, who practises too; user 5 is a stranger; 207 owns the other business
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
select pg_temp.u(200 + n), pg_temp.u(case n when 7 then 102 else 101 end), pg_temp.u(n), n in (1, 7), n in (1, 4), 'active', '2026-01-01'
  from unnest(array[1, 2, 3, 4, 6, 7]) n;
update public.profiles set display_name = 'Emil Petit', street = '1 rue X', postal_code = '75001', city = 'Paris', country_code = 'FR'
 where id = pg_temp.u(2);
-- the hire is taxed at its service's 10 percent, not at the business's usual 20
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, active, valid_from) values
  (pg_temp.u(311), pg_temp.u(101), 'Normal 20 %', 20, 'S', true, true, '2000-01-01'),
  (pg_temp.u(312), pg_temp.u(101), 'Hire 10 %', 10, 'S', false, true, '2000-01-01') on conflict do nothing;
insert into public.services (id, workspace_id, name, price_cents, duration_minutes, offered_as, usual_capacity, delivery, supply_class, vat_rate_id) values
  (pg_temp.u(301), pg_temp.u(101), 'Room hire', 0, 60, 'class', 1, 'on_site', 'general', pg_temp.u(312)),
  (pg_temp.u(302), pg_temp.u(102), 'Their hire', 0, 60, 'class', 1, 'on_site', 'general', null);
insert into public.levels (id, workspace_id, name) values (pg_temp.u(601), pg_temp.u(101), 'Ground floor');
insert into public.offices (id, workspace_id, level_id, name, x, y, w, h) values
  (pg_temp.u(602), pg_temp.u(101), pg_temp.u(601), 'Studio A', 0, 0, 10, 10);
-- 401 the treatment room; 402 Studio A, which is an office; 403 the quiet room, after an approval; 404 the loft, without a
-- price; 409 the other business's room
insert into public.session_rooms (id, workspace_id, name, kind, capacity, place_kind, place_id, reserve_own_work, reserve_approval) values
  (pg_temp.u(401), pg_temp.u(101), 'Treatment room', 'treatment', 6, null, null, true, null),
  (pg_temp.u(402), pg_temp.u(101), 'Studio A', 'yoga', 12, 'office', pg_temp.u(602), true, null),
  (pg_temp.u(403), pg_temp.u(101), 'Quiet room', 'treatment', 6, null, null, true, 'own_work'),
  (pg_temp.u(404), pg_temp.u(101), 'Zinc loft', 'loft', 6, null, null, true, null),
  (pg_temp.u(409), pg_temp.u(102), 'Their room', 'loft', 6, null, null, true, null);
insert into public.session_practitioners (id, workspace_id, display_name, member_id) values
  (pg_temp.u(502), pg_temp.u(101), 'Emil', pg_temp.u(202)), (pg_temp.u(503), pg_temp.u(101), 'Dalia', pg_temp.u(203)),
  (pg_temp.u(506), pg_temp.u(101), 'Noor', pg_temp.u(206)), (pg_temp.u(507), pg_temp.u(102), 'Theirs', pg_temp.u(207));
-- Dalia was an employee until the day after tomorrow, and works for herself from then on
insert into public.session_practitioner_engagements (id, workspace_id, practitioner_id, kind, valid_from, valid_until) values
  (pg_temp.u(521), pg_temp.u(101), pg_temp.u(503), 'employee', '2026-01-01', (now() at time zone 'Europe/Paris')::date + 3),
  (pg_temp.u(522), pg_temp.u(101), pg_temp.u(503), 'contractor', (now() at time zone 'Europe/Paris')::date + 3, null);

-- ── what must be there before a room is hired ─────────────────────────────────────────────────────────────────────
select is(pg_temp.f(pg_temp.reserve(2, 9001, 401, 'own_work', 5, '09:00', '12:00'), 'x'), 'DKO17 no_hire_price', 'a room without a price is not hired');
select is(pg_temp.quote(2, 401, 5, '09:00', '12:00'), 'DKO17 no_hire_price', 'and its price is asked for in vain');
select is(pg_temp.rate(1, 401, 1800), '', 'the owner prices the treatment room');
select is(pg_temp.f(pg_temp.reserve(2, 9002, 401, 'own_work', 5, '09:00', '12:00'), 'x'), 'DKO17 no_billing_customer',
  'nobody to invoice: the room is not hired');
select is(pg_temp.link(4, 502, 202) || '/' || pg_temp.link(2, 502, 202), 'ERR DKN01/ERR DKN01', 'who does not issue invoices links no customer');
select is(pg_temp.f(pg_temp.link(1, 502, 207), 'x') || '/' || pg_temp.f(pg_temp.link(1, 507, 202), 'x'),
  'DKO17 customer_unknown/DKO17 practitioner_unknown', 'nor is a customer or a practitioner of another business linked');
select is(pg_temp.link(1, 502, 202) || pg_temp.link(1, 503, 203) || pg_temp.link(1, 506, 206), '', 'the owner links Emil, Dalia and Noor');
select is(pg_temp.f(pg_temp.reserve(2, 9003, 401, 'own_work', 5, '09:00', '12:00'), 'x'), 'DKO17 no_hire_service', 'no service to invoice it as: not hired');
select is(pg_temp.setting('service', to_jsonb(pg_temp.u(302))), 'DKO17 service_unknown', 'the service of another business is not chosen');
select is(pg_temp.setting('service', to_jsonb(pg_temp.u(301))), 'saved', 'one of its own is');
select is(pg_temp.reservations(), 0::bigint, 'a refusal takes no room');

-- ── who prices a room ─────────────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.rate(4, 401, 100), 'ERR DKN01', 'managing the services alone prices no room');
select pg_temp.admins('["viewFinances", "manageBilling"]');
select is(pg_temp.rate(4, 401, 100), 'ERR DKN01', 'nor do the finances and the billing without the services');
select pg_temp.admins('["manageServices", "viewFinances"]');
select is(pg_temp.rate(4, 401, 1800), '', 'both together do');
select is(pg_temp.rate(1, 409, 100) || '/' || pg_temp.rate(1, 401, 100, 507) || '/' || pg_temp.rate(1, 401, 100, null, 102),
  'ERR DKK41 price_rule_place_unknown/ERR DKK41 price_rule_place_unknown/ERR DKN01', 'nothing of another business is priced');
select is(pg_temp.run_as(1, format('select public.set_price_rule_lines_v1(%L, %L, %L, %L, %L)::text', pg_temp.u(101), 'office', pg_temp.u(602), '[]', pg_temp.u(502))),
  'ERR DKK41 price_rule_place_unknown', 'a place has no price for one practitioner');
select is(pg_temp.run_as(7, format('select count(*)::text from public.price_rule_lines where workspace_id = %L', pg_temp.u(101))), '0', 'the other business reads no rate of this one');

-- ── which price it is ─────────────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.quote(2, 401, 5, '09:00', '12:00'), 'true:-:hour:3:1800:5400:EUR', 'Emil reads what three hours cost before he reserves');
select is(pg_temp.quote(2, 402, 5, '09:00', '11:00'), 'DKO17 no_hire_price', 'a room that is a place without a price has none');
select is(pg_temp.run_as(1, format('select public.set_price_rule_lines_v1(%L, %L, %L, %L)::text', pg_temp.u(101), 'office', pg_temp.u(602),
  '[{"unit": "hour", "price_minor": 2500}]')), '', 'its office is priced, by the call an app of the last release makes');
select is(pg_temp.quote(2, 402, 5, '09:00', '11:00'), 'true:-:hour:2:2500:5000:EUR', 'a room that is a place without a price of its own has the place''s');
select is(pg_temp.rate(1, 402, 3000) || pg_temp.quote(2, 402, 5, '09:00', '11:00'), 'true:-:hour:2:3000:6000:EUR', 'its own price comes before the place''s');
select is(pg_temp.rate(1, 402, 2000, 502) || pg_temp.quote(2, 402, 5, '09:00', '11:00') || ' ' || pg_temp.quote(6, 402, 5, '09:00', '11:00'),
  'true:-:hour:2:2000:4000:EUR true:-:hour:2:3000:6000:EUR', 'Emil''s own rate comes first, and is his alone');
select is(pg_temp.quote(2, 401, 5, '12:00', '09:00') || '/' || pg_temp.quote(2, 409, 5, '09:00', '12:00') || '/' || pg_temp.quote(2, 401, 5, '09:00', '12:00', 503)
  || '/' || pg_temp.quote(5, 401, 5, '09:00', '12:00'), 'DKO17 times/DKO17 room_unknown/DKO17 not_own/ERR DKN01',
  'no price for an impossible time, another business''s room, another practitioner or a stranger');
select pg_temp.admins('["manageServices", "viewRoster"]');
select is(pg_temp.quote(4, 401, 5, '09:00', '12:00', 502), 'true:true:-:-:-:-:-', 'who manages the services learns that it costs something, not how much');

-- ── the price is frozen ───────────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.f(pg_temp.reserve(2, 9010, 401, 'own_work', 5, '09:00', '12:00'), 'state,amount_minor'), 'reserved:-', 'Emil reserves; the answer, kept where the services are managed, names no price');
select is(pg_temp.prices(9010), '3 hour 1800 5400 EUR', 'rate, hours, amount and currency are frozen with the reservation');
select is(pg_temp.rate(1, 401, 2400) || pg_temp.prices(9010), '3 hour 1800 5400 EUR', 'a rate changed later changes nothing');
select is(pg_temp.f(pg_temp.reserve(2, 9010, 401, 'own_work', 5, '09:00', '12:00'), 'replayed') || ' ' || pg_temp.prices(9010), 'true 3 hour 1800 5400 EUR',
  'the same request again prices nothing again');
select is(pg_temp.run_as(1, format('select public.move_session_room_reservation_v1(%L, %L, %L, %L, %L, null, 0, 15)::json ->> %L', pg_temp.u(101), pg_temp.u(9011),
  pg_temp.rid(9010), pg_temp.at(5, '09:00'), pg_temp.at(5, '12:00'), 'state')) || ' ' || pg_temp.prices(9010), 'reserved 3 hour 1800 5400 EUR',
  'other buffers at the same time keep the price');
select is(pg_temp.f(pg_temp.move(2, 9012, 9010, 6, '09:00', '11:00'), 'state') || ' ' || pg_temp.prices(9010), 'reserved 2 hour 2400 4800 EUR, 3 hour 1800 5400 EUR',
  'another time is priced again, and the earlier price is kept');
select is(pg_temp.f(pg_temp.move(2, 9013, 9010, 6, '09:00', '11:00', 404), 'x') || ' ' || pg_temp.held(9010), 'DKO17 no_hire_price Treatment room 6 09:00',
  'a move to a room without a price leaves it where it is');

-- ── who reads it ──────────────────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.read(2, 9010)::jsonb #>> '{prices,0,amount_minor}' || ' ' || jsonb_array_length(pg_temp.read(2, 9010)::jsonb -> 'prices'), '4800 2', 'Emil reads his price and the earlier one');
select is(pg_temp.f(pg_temp.read(4, 9010), 'x') || '/' || pg_temp.f(pg_temp.read(6, 9010), 'x') || '/' || pg_temp.f(pg_temp.read(5, 9010), 'x') || '/' || pg_temp.f(pg_temp.read(7, 9010), 'x'),
  'DKO17 unknown/DKO17 unknown/ERR DKN01/ERR DKN01', 'the services and the roster, another practitioner, a stranger and another business read none');
select is(pg_temp.f(pg_temp.read(2, 9010, 'assistant-1'), 'x'), 'DKO17 unknown', 'nor does an assistant');
select is((select string_agg(pg_temp.run_as(n, 'select (select count(*) from public.session_room_hires) || ''-'' || (select count(*) from public.session_practitioner_billing_customers)'), ' ' order by n)
  from unnest(array[1, 2, 4, 6, 7]) n), '2-3 0-0 0-0 0-0 0-0', 'the table itself is read with the finances only');
select pg_temp.admins('["viewFinances"]');
select is(pg_temp.read(4, 9010)::jsonb #>> '{prices,0,amount_minor}', '4800', 'the finances read it, without the services');
-- Emil's profile gets the account of Mia, linked by person [p_by], an hour after the reservation was made: which price she then
-- reads of it and is quoted for it; the link is undone again
create function pg_temp.hire_of_the_linked(p_by int) returns text language plpgsql as $f$
declare v text; r public.session_room_reservations;
begin
  perform pg_temp.admins('["manageServices", "manageMembers"]');
  alter table public.session_room_reservations disable trigger user;
  update public.session_room_reservations set created_datetime = created_datetime - interval '1 hour' where id = pg_temp.rid(9010) returning * into r;
  v := right(pg_temp.run_as(p_by, format('select (public.session_practitioner_account_v1(%L, %L, %L, %L) ->> ''member_id'')', pg_temp.u(101), pg_temp.u(502),
         pg_temp.u(204), (select revision from public.session_practitioners where id = pg_temp.u(502)))), 3)
    || ' ' || coalesce(pg_temp.f(pg_temp.read(4, 9010), 'x'), '') || coalesce((case when pg_temp.read(4, 9010) like '{%' then pg_temp.read(4, 9010)::jsonb #>> '{prices,0,amount_minor}' end), '')
    || ' ' || pg_temp.f(pg_temp.run_as(4, format('select public.session_room_hire_quote_v1(%L, %L, %L, %L, null, %L)::text', pg_temp.u(101), r.room_id,
         r.starts_at, r.ends_at, r.id)), 'charged,hidden,amount_minor');
  raise exception 'undone';
exception when raise_exception then
  return v;
end $f$;
select is(pg_temp.hire_of_the_linked(4), '204 DKO17 unknown true:true:-', 'an account somebody gives themself reads the price of what is reserved from then on');
select is(pg_temp.hire_of_the_linked(1), '204 -4800 true:-:4800', 'one the owner gives reads the earlier ones too');
select pg_temp.admins('["manageServices", "viewRoster"]');
select is(pg_temp.run_as(2, 'insert into public.session_room_hire_charges (workspace_id) values (null) returning id::text') || '/'
  || pg_temp.run_as(1, 'update public.session_room_hires set amount_minor = 1 returning id::text'), 'ERR 42501/ERR 42501', 'nobody writes a price or a charge directly');

-- ── what is not hired ─────────────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.f(pg_temp.reserve(2, 9020, 404, 'business', 5, '09:00', '12:00'), 'state') || ' ' || pg_temp.prices(9020), 'reserved none', 'the business''s sessions cost nothing');
select is(pg_temp.f(pg_temp.reserve(1, 9021, 404, 'not_bookable', 5, '13:00', '14:00'), 'state') || ' ' || pg_temp.prices(9021), 'reserved none', 'nor does a blocked room');
select is(pg_temp.f(pg_temp.reserve(3, 9022, 404, 'own_work', 2, '09:00', '12:00'), 'state') || ' ' || pg_temp.prices(9022), 'reserved none', 'nor an employee''s own work');
select is(pg_temp.f(pg_temp.reserve(3, 9023, 401, 'own_work', 3, '09:00', '11:00'), 'state') || ' ' || pg_temp.prices(9023), 'reserved 2 hour 2400 4800 EUR',
  'from the day the employment ended the same person hires');

-- ── cancelling ────────────────────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.setting('late_share', '50'), 'saved', 'a late cancellation costs half from now on');
select is((select string_agg(pg_temp.f(pg_temp.reserve(2, 9030 + n, 401, 'own_work', 10 + n, '09:00', '12:00'), 'state'), ' ') from generate_series(0, 5) n),
  'reserved reserved reserved reserved reserved reserved', 'six reservations of three hours at 24.00');
select is(pg_temp.shift(9030, now() + interval '24 hours 1 minute') || ' ' || pg_temp.f(pg_temp.cancel(2, 9130, 9030), 'state,late_charge') || ' ' || pg_temp.owed(9030),
  'reserved cancelled:false none', 'cancelled a minute before the deadline it costs nothing');
select is(pg_temp.shift(9031, now() + interval '23 hours 59 minutes') || ' ' || pg_temp.f(pg_temp.cancel(2, 9131, 9031), 'state,late_charge') || ' ' || pg_temp.owed(9031),
  'reserved cancelled:true late_cancellation 3600 open', 'a minute after it, half');
select is(pg_temp.f(pg_temp.cancel(2, 9131, 9031), 'state,replayed') || ' ' || pg_temp.owed(9031), 'cancelled:true late_cancellation 3600 open', 'the same cancelling again owes nothing more');
select is(pg_temp.shift(9032, now() + interval '20 hours') || ' ' || pg_temp.f(pg_temp.cancel(1, 9132, 9032), 'state,late_charge') || ' ' || pg_temp.owed(9032),
  'reserved cancelled:false none', 'the business that takes a room back charges nobody');
select is(pg_temp.setting('late_share', '100') || ' ' || pg_temp.shift(9033, now() + interval '3 hours') || ' '
  || pg_temp.f(pg_temp.cancel(2, 9133, 9033), 'late_charge') || ' ' || pg_temp.owed(9033), 'saved reserved true late_cancellation 3600 open',
  'the share is the one told when it was reserved');
select is(pg_temp.shift(9034, now() - interval '1 hour') || ' ' || pg_temp.f(pg_temp.cancel(2, 9134, 9034), 'x') || ' ' || pg_temp.state_of(9034),
  'reserved DKO17 cancel_closed reserved', 'once it has begun it is not cancelled any more');
select is(pg_temp.shift(9034, pg_temp.at(20, '09:00')), 'reserved', 'that one is put back');

-- ── a request that waits ──────────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.rate(1, 403, 1000), '', 'the quiet room, reserved after an approval, is priced');
select is((select string_agg(pg_temp.f(pg_temp.reserve(2, 9040 + n, 403, 'own_work', 10 + n, '09:00', '11:00'), 'state'), ' ') from generate_series(0, 2) n) || ' ' || pg_temp.prices(9040),
  'requested requested requested 2 hour 1000 2000 EUR', 'the price is told and frozen while the request waits');
select is(pg_temp.shift(9040, now() + interval '3 hours') || ' ' || pg_temp.f(pg_temp.cancel(2, 9140, 9040), 'late_charge') || ' ' || pg_temp.owed(9040), 'requested false none', 'a request withdrawn costs nothing, however late');
select pg_temp.answer(1, 9041, false), pg_temp.answer(1, 9042, true);
select is(pg_temp.state_of(9041) || ', ' || pg_temp.state_of(9042) || ' ' || pg_temp.prices(9042), 'cancelled declined, reserved 2 hour 1000 2000 EUR',
  'of two others one is declined, and one approved at the price told');

-- ── the month's invoice ───────────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.shift(9010, pg_temp.last_month(3, '09:00')) || ' ' || pg_temp.shift(9035, pg_temp.last_month(4, '09:00')) || ' ' || pg_temp.shift(9041, pg_temp.last_month(5, '09:00'))
  || ' ' || pg_temp.shift(9042, pg_temp.last_month(5, '09:00')) || ' ' || pg_temp.shift(9020, pg_temp.last_month(6, '09:00')) || ' ' || pg_temp.shift(9022, pg_temp.last_month(7, '09:00')),
  'reserved reserved cancelled declined reserved reserved reserved', 'last month, Emil used the rooms three times for himself and once for the business');
select is(pg_temp.bill(4) || '/' || pg_temp.bill(2) || '/' || pg_temp.bill(7), 'ERR DKN01/ERR DKN01/ERR DKN01', 'only who issues invoices closes the month');
select pg_temp.switch('sessionRoomHire', false);
select is(pg_temp.bill(1) || ' ' || pg_temp.owed(9010), '0 none', 'with the feature off nothing is invoiced');
select pg_temp.switch('sessionRoomHire', true);
select is(pg_temp.bill(1), '1', 'closing the month makes one invoice');
select is(pg_temp.owed(9010) || ', ' || pg_temp.owed(9035) || ', ' || pg_temp.owed(9042), 'hire 4800 14000/3, hire 7200 14000/3, hire 2000 14000/3',
  'the invoice has one line per reservation and totals the prices told');
select is(pg_temp.owed(9041) || ' ' || pg_temp.owed(9020) || ' ' || pg_temp.owed(9022), 'none none none', 'the declined one, the business''s and the employee''s are not on it');
select is(pg_temp.owed(9031), 'late_cancellation 3600 open', 'nor is what is owed for this month');
select is(pg_temp.bill(1) || ' ' || (select count(*) from public.invoices where workspace_id = pg_temp.u(101)), '0 1', 'closing it twice invoices nothing twice');
select is((select concat_ws(' ', i.member_id = pg_temp.u(202), i.issuer_member_id = pg_temp.u(201), (i.vat_totals #>> '{0,percent}')::numeric::int, left(i.lines #>> '{0,label}', 51)) from public.invoices i where i.workspace_id = pg_temp.u(101)),
  't t 10 Room hire · Treatment room · ' || to_char(pg_temp.last_month(3, '09:00') at time zone 'Europe/Paris', 'YYYY-MM-DD') || ' 09:00–11:00',
  'it goes to the linked customer, at the rate of the chosen service, and names service, room and time');
select is(pg_temp.f(pg_temp.read(2, 9010)::jsonb ->> 'charge', 'kind,amount_minor'), 'hire:4800', 'Emil reads what he was charged');

-- the job issues in the name of whoever linked the customer
select is(pg_temp.shift(9034, pg_temp.last_month(8, '09:00')) || ' ' || public.session_room_hire_bill_tick(), 'reserved 1', 'the job closes the month without a person');
select is((select i.issuer_member_id from public.session_room_hire_charges c join public.invoices i on i.id = c.invoice_id where c.reservation_id = pg_temp.rid(9034)),
  pg_temp.u(201), 'in the name of who linked the customer');

-- ── one reservation at a time ─────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.f(pg_temp.invoice(1, 9200, 9023), 'x'), 'DKO17 hire_not_due', 'a reservation to come is not invoiced');
select is(pg_temp.shift(9023, pg_temp.at(0, '00:00') - interval '1 day') || ' ' || pg_temp.invoice(4, 9201, 9023) || ' ' || pg_temp.invoice(3, 9201, 9023), 'reserved ERR DKN01 ERR DKN01', 'nor by who does not issue invoices');
update public.profiles set display_name = 'Dalia Roy', street = '2 rue Y', postal_code = '75002', city = 'Paris', country_code = 'FR' where id = pg_temp.u(3);
-- the price was agreed for a day on which Dalia hires; that she is an employee on the day it was used takes nothing away
select is(public.session_room_hire_employed(pg_temp.u(101), pg_temp.u(503), pg_temp.at(-1, '12:00'))::text, 'true', 'Dalia is an employee on the day the room was used');
create temp table answers as select 1 as n, pg_temp.invoice(1, 9203, 9023) as a;
insert into answers select 2, pg_temp.invoice(1, 9203, 9023);
insert into answers select 3, pg_temp.invoice(1, 9204, 9023);
select is((select string_agg(pg_temp.f(a, 'replayed'), ' ' order by n) || ' ' || count(distinct a::jsonb ->> 'invoice_id') from answers), 'false true true 1',
  'invoiced once; after a lost answer, and under another request, it is the same invoice');
select is(pg_temp.owed(9023), 'hire 4800 4800/1', 'for the price told, though she was employed that day');
update public.session_practitioner_engagements set valid_until = (now() at time zone 'Europe/Paris')::date - 5 where id = pg_temp.u(521);
select is(pg_temp.setting('invoicing', '"reservation"') || ' ' || pg_temp.bill(1) || ' ' || pg_temp.owed(9031) || ', ' || pg_temp.owed(9033), 'saved 2 late_cancellation 3600 3600/1, late_cancellation 3600 3600/1',
  'a business that invoices each reservation does not wait for the month''s end');

-- ── an invoice that cannot be made yet ────────────────────────────────────────────────────────────────────────────
select is(pg_temp.f(pg_temp.reserve(6, 9050, 401, 'own_work', 30, '09:00', '10:00'), 'state') || ' ' || pg_temp.shift(9050, pg_temp.last_month(9, '09:00')), 'reserved reserved', 'Noor, whose address nobody knows, used a room');
select is(pg_temp.f(pg_temp.reserve(6, 9051, 401, 'own_work', 31, '09:00', '10:00'), 'state'), 'reserved', 'and will use it once more');
update public.members set status = 'exited' where id = pg_temp.u(206);
select is(pg_temp.bill(1) || ' ' || pg_temp.owed(9050), '0 hire 2400 unknown_subject', 'what cannot be invoiced says why and stays owed');
select is(pg_temp.link(1, 506, 202) || pg_temp.bill(1) || ' ' || pg_temp.owed(9050), '1 hire 2400 2400/1', 'linked to a customer who can be invoiced, it is');
-- a fault of the server at one customer is kept with its reason, and a business that fails as a whole does not end the hourly run
select is(pg_temp.shift(9051, pg_temp.last_month(10, '09:00')), 'reserved', 'one more hour, last month');
create function pg_temp.fault() returns trigger language plpgsql as $f$ begin raise exception 'synthetic' using errcode = 'XX000'; end $f$;
create trigger synthetic_fault before insert on public.invoices for each row
  when (new.member_id = '00000000-0000-4000-8000-000095410202') execute function pg_temp.fault();
select is(pg_temp.bill(1) || ' ' || pg_temp.owed(9051), '0 hire 2400 server_fault', 'a fault of the server is kept at the charge');
select is((select string_agg(concat_ws(' ', r.member_id = pg_temp.u(202), r.code, r.detail), ', ') from public.billing_refusals r where r.kind = 'room_hire'),
  't server_fault XX000', 'and in the list of what was not issued');
drop trigger synthetic_fault on public.invoices;
create trigger synthetic_fault before update on public.session_room_hire_charges for each row execute function pg_temp.fault();
select is(public.session_room_hire_bill_tick(), 0, 'a business that fails does not end the run over all of them');
select is((select count(*)::int from public.billing_refusals r where r.kind = 'room_hire' and r.member_id is null and r.code = 'server_fault'), 1, 'it is written down');
drop trigger synthetic_fault on public.session_room_hire_charges;
select is(public.session_room_hire_bill_tick() || ' ' || pg_temp.owed(9051), '1 hire 2400 2400/1', 'the next run invoices it');
select is((select count(*)::int from public.billing_refusals), 0, 'and nothing is left of either');

-- ── a place rented out ────────────────────────────────────────────────────────────────────────────────────────────
insert into public.billing_parties (member_id, workspace_id, company) values (pg_temp.u(204), pg_temp.u(101), 'Atelier M');
select matches(pg_temp.run_as(1, format('select public.space_rental_book_v2(%L, %L, %L, %L, %L, %L, null, null, %L)::json ->> %L', pg_temp.u(101), pg_temp.u(9060), pg_temp.u(204), 'office', pg_temp.u(602),
  pg_temp.at(8, '09:00'), pg_temp.at(8, '11:00'), 'amount_cents')), '^5000$', 'the office is rented for its own charge');
select is(pg_temp.f(pg_temp.reserve(2, 9061, 402, 'own_work', 8, '10:00', '12:00'), 'x') || ' ' || pg_temp.prices(9061), 'DKO17 room_taken none', 'the room it is cannot be hired for the same time');

-- ── an assistant, and the list of rooms ───────────────────────────────────────────────────────────────────────────
select is((select string_agg(x ->> 'name' || ' ' || coalesce(x #>> '{refusal,reason}', 'free'), ', ' order by x ->> 'name') from jsonb_array_elements(pg_temp.run_as(2, format(
  'select public.session_room_reserve_check_v1(%L, %L, %L, %L)::text', pg_temp.u(101), 'own_work', pg_temp.at(9, '09:00'), pg_temp.at(9, '11:00')))::jsonb) x),
  'Quiet room free, Studio A free, Treatment room free, Zinc loft no_hire_price', 'the list of rooms says which one cannot be hired');
-- Emil connected an assistant that may reserve a room
insert into auth.identities (id, provider_id, user_id, identity_data, provider, created_at, updated_at)
select gen_random_uuid(), 'google-9541-' || n, pg_temp.u(n), jsonb_build_object('sub', 'google-9541-' || n), 'google', now(), now()
  from unnest(array[2]) n;
delete from public.identity_authority;
insert into public.identity_authority (kind, issuer) values ('native', 'https://auth.deskilo.test/auth/v1');
insert into public.mcp_clients (client_id, name) values ('claude-test', 'Test assistant') on conflict do nothing;
update public.mcp_runtime set enabled = true;
update public.mcp_limits set calls_per_minute = 1000, mutations_per_minute = 100;
do $$
declare n int;
begin
  foreach n in array array[2] loop
    perform pg_temp.act_as(n);
    perform public.finalize_identity_binding();
  end loop;
  perform set_config('request.jwt.claims', '', true);
end $$;
insert into public.mcp_eligibility_grants (installation_id, binding_id, local_user_id, decision_id, decision, status, decided_by, expires_at)
select public.installation_id(), id, local_user_id, gen_random_uuid(), 'approved', 'active', local_user_id, now() + make_interval(days => 30)
  from public.identity_bindings where local_user_id = pg_temp.u(2) and status = 'active';
insert into public.workspace_mcp_policies (workspace_id, installation_id, revision, enabled, operations, target_ceiling)
values (pg_temp.u(101), public.installation_id(), 1, true, array['reserve_room'], 'workspace');
insert into public.mcp_connections (installation_id, local_user_id, binding_id, client_id)
select public.installation_id(), local_user_id, id, 'claude-test' from public.identity_bindings
 where local_user_id = pg_temp.u(2) and status = 'active';
insert into public.mcp_connection_scopes (connection_id, workspace_id, operations, target_ceiling)
select id, pg_temp.u(101), array['reserve_room'], 'workspace' from public.mcp_connections where local_user_id = pg_temp.u(2);
select is(pg_temp.ask(2, 9070, 'Zinc loft', 'own_work', 9, '09:00', '11:00') || ' ' || pg_temp.confirm(2, 9070) || ' ' || pg_temp.ask(2, 9070, 'Zinc loft', 'own_work', 9, '09:00', '11:00'),
  'requires_confirmation: acknowledged conflict:no_hire_price', 'an assistant is told why a room is not hired');
select is(pg_temp.ask(2, 9071, 'Treatment room', 'own_work', 9, '09:00', '11:00', 'price_minor'), 'requires_confirmation: -', 'it is not told the price');
select is((select preview #>> '{target,price_minor}' || ' ' || (preview #>> '{target,currency}') from public.mcp_action_confirmations where request_id = pg_temp.u(9071)), '4800 EUR', 'its person reads it before confirming');
select is(pg_temp.confirm(2, 9071) || pg_temp.rate(1, 401, 2600) || ' ' || pg_temp.ask(2, 9071, 'Treatment room', 'own_work', 9, '09:00', '11:00'), 'acknowledged conflict:confirmation_stale', 'a price changed since is confirmed again');

-- ── the feature off ───────────────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.f(pg_temp.reserve(2, 9080, 401, 'own_work', 15, '14:00', '16:00'), 'state') || ' ' || pg_temp.prices(9080), 'reserved 2 hour 2600 5200 EUR', 'one more is hired');
select pg_temp.switch('sessionRoomHire', false);
select is(pg_temp.quote(2, 401, 16, '09:00', '12:00'), 'false:-:-:-:-:-:-', 'with the feature off nothing costs anything');
select is(pg_temp.f(pg_temp.reserve(2, 9081, 404, 'own_work', 16, '09:00', '12:00'), 'state') || ' ' || pg_temp.prices(9081), 'reserved none', 'a room is reserved without a price');
select is(pg_temp.shift(9080, now() + interval '3 hours') || ' ' || pg_temp.f(pg_temp.cancel(2, 9180, 9080), 'x') || ' ' || pg_temp.owed(9080), 'reserved DKO17 cancel_closed none', 'too late to cancel is too late again');
select is(pg_temp.f(pg_temp.cancel(1, 9181, 9080), 'state,late_charge') || ' ' || pg_temp.owed(9080), 'cancelled:false none', 'the business still cancels it, for nothing');
select is(pg_temp.rate(1, 401, 100), 'ERR DKK40', 'and no room is priced');
select pg_temp.switch('sessionRoomHire', true);
select pg_temp.switch('standaloneInvoicing', false);
select is(pg_temp.quote(2, 401, 16, '09:00', '12:00'), 'false:-:-:-:-:-:-', 'without invoices of its own nothing is hired either');

select * from finish();
rollback;
