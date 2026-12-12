-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #2833 slice 3 (1143): directory.availability.read. Anyone may ask a published business whether a resource type is
-- free for a party in an interval; the host answers one status from its own places and clock, its public services of
-- that type as indicative offers, and never a booking, a name or a place id. A type it does not book or publish, or a
-- business that is not published, is unsupported, never unavailable; an interval outside the published bounds is
-- too_wide; asked too often, it is rate_limited. #4788 (1151): the caller is read from the ONE header the installation
-- states (cf-connecting-ip, the last x-forwarded-for hop, or none: only the business's ceiling). Rolled back.
begin;
select plan(33);

create or replace function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select format('00000000-0000-4000-8000-%s', lpad(n::text, 12, '0'))::uuid
$f$;
grant execute on function pg_temp.u(int) to anon, authenticated;
create temp table answers (k text primary key, a jsonb) on commit drop;
grant all on table answers to anon;
select set_config('t.from', (date_trunc('day', now()) + interval '1 day 9 hours')::text, true);
select set_config('t.to', (date_trunc('day', now()) + interval '1 day 17 hours')::text, true);

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values (pg_temp.u(1), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'avail2833@deskilo.test', '', now(), now(), now());
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by) values
  (pg_temp.u(101), 'Public 2833 avail', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1)),
  (pg_temp.u(102), 'Private 2833 avail', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1));
update public.workspaces set feature_flags = feature_flags || '{"publicListings": true, "placeBooking": true}'::jsonb
 where id in (pg_temp.u(101), pg_temp.u(102));
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active'),
  (pg_temp.u(202), pg_temp.u(102), pg_temp.u(1), true, true, 'active');
insert into public.levels (id, workspace_id, name) values (pg_temp.u(301), pg_temp.u(101), 'Ground');
insert into public.offices (id, workspace_id, level_id, name, x, y, w, h) values
  (pg_temp.u(302), pg_temp.u(101), pg_temp.u(301), 'Open space', 0, 0, 10, 10);
insert into public.desks (id, workspace_id, office_id, x, y, w, h) values
  (pg_temp.u(303), pg_temp.u(101), pg_temp.u(302), 1, 1, 4, 2);
insert into public.seats (id, workspace_id, desk_id, x, y) values
  (pg_temp.u(304), pg_temp.u(101), pg_temp.u(303), 1, 1),
  (pg_temp.u(305), pg_temp.u(101), pg_temp.u(303), 3, 1);
insert into public.reservations (workspace_id, member_id, seat_id, starts_at, ends_at)
values (pg_temp.u(101), pg_temp.u(201), pg_temp.u(304), current_setting('t.from')::timestamptz,
        current_setting('t.to')::timestamptz);
insert into public.services (id, workspace_id, name, price_cents, active, is_public, offer_unit, offer_resource,
                             offer_party_size, offer_eligibility, offer_fees_cents) values
  (pg_temp.u(401), pg_temp.u(101), 'Day desk', 2500, true, true, 'day', 'desk', 1, 'anyone', 0),
  (pg_temp.u(402), pg_temp.u(101), 'Yoga class', 1500, true, true, 'session', 'class', 1, 'anyone', 0),
  (pg_temp.u(403), pg_temp.u(102), 'Day desk', 2500, true, true, 'day', 'desk', 1, 'anyone', 0);

select set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(1), 'role', 'authenticated')::text, true);
set local role authenticated;
select public.save_workspace_public_page(pg_temp.u(101), '{}', true, 'patch');
reset role;
select set_config('request.jwt.claims', '{"role": "anon"}', true);
set local role anon;

select is((select o -> 'limits' from jsonb_array_elements(public.public_network_descriptor() -> 'operations') o
            where o ->> 'id' = 'directory.availability.read'),
          '{"max_interval_days": 31, "answer_ttl_seconds": 300, "reads_per_minute": 20, "business_reads_per_minute": 600}'::jsonb,
          'the descriptor lists the read with the bounds it applies');

insert into answers values
  ('one', public.public_availability_read(pg_temp.u(101), current_setting('t.from')::timestamptz,
                                          current_setting('t.to')::timestamptz, 'desk', 1)),
  ('two', public.public_availability_read(pg_temp.u(101), current_setting('t.from')::timestamptz,
                                          current_setting('t.to')::timestamptz, 'desk', 2)),
  ('class', public.public_availability_read(pg_temp.u(101), current_setting('t.from')::timestamptz,
                                            current_setting('t.to')::timestamptz, 'class', 1)),
  ('private', public.public_availability_read(pg_temp.u(102), current_setting('t.from')::timestamptz,
                                              current_setting('t.to')::timestamptz, 'desk', 1)),
  ('wide', public.public_availability_read(pg_temp.u(101), current_setting('t.from')::timestamptz,
                                           current_setting('t.from')::timestamptz + interval '32 days', 'desk', 1)),
  ('past', public.public_availability_read(pg_temp.u(101), now() - interval '1 day', now() + interval '1 hour',
                                           'desk', 1));

select is((select a ->> 'status' from answers where k = 'one'), 'available',
          'one free seat answers a party of one: available');
select is((select a -> 'offers' from answers where k = 'one'),
          '[{"name": "Day desk", "amount_minor": 2500, "currency": "EUR", "tax_treatment": "none", "certainty": "indicative", "unit": "day", "resource": "desk", "party_size": 1, "eligibility": "anyone", "fees_minor": 0}]'::jsonb,
          'its offers are the public services of that type, indicative, with their terms');
select is((select a ->> 'time_zone' from answers where k = 'one'), 'Europe/Paris', 'the host names its time zone');
select is((select ((a ->> 'expires_at')::timestamptz - (a ->> 'checked_at')::timestamptz) from answers where k = 'one'),
          interval '300 seconds', 'an answer expires when the host says');
select ok((select position(pg_temp.u(304)::text in a::text) = 0 and position(pg_temp.u(305)::text in a::text) = 0
                  and position(pg_temp.u(201)::text in a::text) = 0 and not a ? 'bookings'
             from answers where k = 'one'),
          'no place id, member or booking in the answer');
select is((select a ->> 'status' from answers where k = 'two'), 'unavailable',
          'the other seat is booked: a party of two is unavailable');
select is((select a ->> 'status' from answers where k = 'class'), 'unsupported',
          'a type it publishes but does not book as a place is unsupported, never unavailable');
select is((select a ->> 'status' from answers where k = 'private'), 'unsupported',
          'a business that is not published is unsupported');
select is((select a ->> 'status' from answers where k = 'wide'), 'too_wide', 'more than 31 days is too wide');
select is((select a ->> 'status' from answers where k = 'past'), 'too_wide', 'an interval starting in the past is too wide');
select throws_ok($$ select * from public.public_availability_reads $$, '42501', null,
                 'nobody outside the read sees how often it was asked');

-- #4788 -- the default is the hosted edge's header, and the descriptor publishes the choice
select is(public.public_network_descriptor() ->> 'caller_address_header', 'cf-connecting-ip',
          'the descriptor publishes the header the caller is read from, by default the hosted edge''s');
-- caller A (behind the gateway's hop 10.0.0.1) has used up its minute; caller B (10.0.0.2) has not; this installation
-- states its own proxy's header
reset role;
update public.installation_identity set caller_address_header = 'x-forwarded-for';
set local role anon;
create or replace function pg_temp.ask_as(p_hops text) returns text language plpgsql as $f$
begin
  perform set_config('request.headers', json_build_object('x-forwarded-for', p_hops)::text, true);
  return public.public_availability_read(pg_temp.u(101), current_setting('t.from')::timestamptz,
                                         current_setting('t.to')::timestamptz, 'desk', 1) ->> 'status';
end;
$f$;
grant execute on function pg_temp.ask_as(text) to anon;
create or replace function pg_temp.ask_with(p_headers jsonb) returns text language plpgsql as $f$
begin
  perform set_config('request.headers', p_headers::text, true);
  return public.public_availability_read(pg_temp.u(101), current_setting('t.from')::timestamptz,
                                         current_setting('t.to')::timestamptz, 'desk', 1) ->> 'status';
end;
$f$;
grant execute on function pg_temp.ask_with(jsonb) to anon;
create or replace function pg_temp.business_reads() returns int language sql as $f$
  select reads from public.public_availability_reads where workspace_id = pg_temp.u(101) and caller = '*'
$f$;
select is(pg_temp.ask_as('10.0.0.1'), 'available', 'caller A is answered');
reset role;
update public.public_availability_reads set reads = 20 where workspace_id = pg_temp.u(101) and caller <> '*';
set local role anon;
select is(pg_temp.ask_as('10.0.0.1'), 'rate_limited', 'a caller asking more than its reads per minute is rate limited');
select is(pg_temp.ask_as('198.51.100.7, 10.0.0.1'), 'rate_limited',
          'a value the client puts in front of the gateway''s hop does not make it another caller');
select is(pg_temp.ask_as('10.0.0.2'), 'available', 'another caller of the same business is still answered');
select is(pg_temp.ask_with('{"cf-connecting-ip": "10.0.0.9", "x-forwarded-for": "10.0.0.1"}'), 'rate_limited',
          'behind its own proxy, a cf-connecting-ip the client sends does not make it another caller');
reset role;
update public.installation_identity set caller_address_header = 'cf-connecting-ip';
insert into public.public_availability_reads (workspace_id, minute, caller, reads)
values (pg_temp.u(101), date_trunc('minute', now()), md5(date_trunc('minute', now())::text || '|2001:db8:1:2::/64'), 20);
set local role anon;
select is(pg_temp.ask_with('{"cf-connecting-ip": "2001:db8:1:2::abcd"}'), 'rate_limited',
          'another address in the same IPv6 /64 is the same caller');
select is(pg_temp.ask_with('{"cf-connecting-ip": "::ffff:10.0.0.1"}'), 'rate_limited',
          'an IPv4 address written as IPv6 is that IPv4 caller');
select is(pg_temp.ask_with('{"cf-connecting-ip": "::ffff:10.0.0.9"}'), 'available',
          'and another IPv4 address written so is another caller');
select is(pg_temp.ask_with('{"cf-connecting-ip": "10.0.0.1", "x-forwarded-for": "10.0.0.2"}'), 'rate_limited',
          'the address the edge names wins over a forged x-forwarded-for');
-- (the first answers, asked with no header, made 'unknown' a caller, and the update above put it over its minute)
select is(pg_temp.ask_as('10.0.0.2'), 'rate_limited',
          'behind the edge, x-forwarded-for names nobody: the request counts as the one caller ''unknown''');
reset role;
update public.installation_identity set caller_address_header = 'x-forwarded-for';
select set_config('t.business', pg_temp.business_reads()::text, true);
set local role anon;
select pg_temp.ask_as('10.0.0.1');
reset role;
select is(pg_temp.business_reads(), current_setting('t.business')::int,
          'a caller over its own limit does not count toward the business');
set local role anon;
reset role;
update public.public_availability_reads set reads = 20
 where workspace_id = pg_temp.u(101) and caller = md5(date_trunc('minute', now())::text || '|unknown');
insert into public.public_availability_reads (workspace_id, minute, caller, reads)
select pg_temp.u(101), date_trunc('minute', now()), md5(date_trunc('minute', now())::text || '|unknown'), 20
 where not exists (select 1 from public.public_availability_reads
                    where caller = md5(date_trunc('minute', now())::text || '|unknown'));
set local role anon;
select is(pg_temp.ask_with('{"x-forwarded-for": "not an address"}'), 'rate_limited',
          'requests without an address share one caller and its limit');
select ok((select (set_config('request.headers', '{"x-forwarded-for": "10.0.0.1"}', true) is not null)
             and (public.public_availability_read(pg_temp.u(101), current_setting('t.from')::timestamptz,
                    current_setting('t.to')::timestamptz, 'desk', 1) ->> 'retry_after')::int between 1 and 60),
          'a limited caller is told when to ask again');
reset role;
update public.public_availability_reads set reads = 600 where workspace_id = pg_temp.u(101) and caller = '*';
set local role anon;
select is(pg_temp.ask_as('10.0.0.3'), 'rate_limited', 'past the business''s ceiling, every caller is rate limited');

-- #4788 -- none: no header names the caller, so nobody is counted alone; the business's ceiling still applies
reset role;
update public.public_availability_reads set reads = 0 where workspace_id = pg_temp.u(101) and caller = '*';
update public.installation_identity set caller_address_header = 'none';
select set_config('t.callers', (select count(*) from public.public_availability_reads
                                 where workspace_id = pg_temp.u(101) and caller <> '*')::text, true);
set local role anon;
select is(pg_temp.ask_as('10.0.0.1'), 'available', 'with none, a caller over its own minute is still answered');
reset role;
select is((select count(*) from public.public_availability_reads where workspace_id = pg_temp.u(101) and caller <> '*'),
          current_setting('t.callers')::bigint, 'with none, no caller is counted');
update public.public_availability_reads set reads = 600 where workspace_id = pg_temp.u(101) and caller = '*';
set local role anon;
select is(pg_temp.ask_as('10.0.0.1'), 'rate_limited', 'with none, the business''s ceiling still applies');
reset role;

-- #4788 -- only the instance operator states it, with the second factor, and only one of the three values
select set_config('request.jwt.claims', '{"role": "anon"}', true);
set local role anon;
select throws_ok($$ select public.instance_set_caller_address_header('none') $$, '42501', null,
                 'nobody anonymous states the header');
reset role;
select set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(1), 'role', 'authenticated')::text, true);
set local role authenticated;
select throws_ok($$ select public.instance_set_caller_address_header('none') $$, 'P0001', null,
                 'a business owner who is not the instance operator does not state it');
reset role;
select is((select caller_address_header from public.installation_identity), 'none', 'a refused call changed nothing');

select * from finish();
rollback;
