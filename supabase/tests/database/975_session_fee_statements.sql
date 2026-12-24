-- SPDX-License-Identifier: AGPL-3.0-or-later
-- What a freelance teacher earns is confirmed once a period and owed once, whether their invoice comes before or after. The
-- rule in force on a session's day counts, the service's before the engagement's; a session is on one statement for each
-- teacher who gave it; what is not settled is listed and comes later; a teacher reads their own lines alone. Rolled back.
-- What a race would be: two people proposing or confirming at once. Every command waits for the one before it in the same
-- business, and the second finds what the first left.
begin;
select plan(137);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00009751' || lpad(n::text, 4, '0'))::uuid;
$$;
-- [p_sql] as person [n] (with [p_claims] added to the token): its answer, or the refusal's code with its detail
create function pg_temp.run_as(n int, p_sql text, p_claims jsonb default '{}') returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', (jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2') || p_claims)::text, true);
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
-- the field [k] of an answer, or the refusal's code and reason
create function pg_temp.f(p text, k text) returns text language sql immutable as $f$
  select case when p like '{%' then p::jsonb #>> string_to_array(k, '.')
              when p like 'ERR % {%' then split_part(p, ' ', 2) || coalesce(' ' || (substr(p, position('{' in p))::jsonb ->> 'reason'), '')
              else p end
$f$;
-- the first day of the month [n] months ago
create function pg_temp.m(n int) returns date language sql as $f$
  select (date_trunc('month', public.workspace_today(pg_temp.u(101))::timestamp) - make_interval(months => n))::date
$f$;
create function pg_temp.st(p_supplier int, n int) returns public.session_fee_statements language sql as $f$
  select t from public.session_fee_statements t where t.supplier_id = pg_temp.u(p_supplier) and t.period_start = pg_temp.m(n)
$f$;
create function pg_temp.rule(n int, p_req int, p_rule jsonb) returns text language sql as $f$
  select pg_temp.run_as(n, format('select public.session_fee_rule_save_v1(%L, %L, %L)::text', pg_temp.u(101), pg_temp.u(p_req), p_rule))
$f$;
create function pg_temp.propose(n int, p_req int, p_supplier int, p_month int) returns text language sql as $f$
  select pg_temp.run_as(n, format('select public.session_fee_statement_propose_v1(%L, %L, %L, %L)::text', pg_temp.u(101), pg_temp.u(p_supplier),
    pg_temp.m(p_month) + 9, pg_temp.u(p_req)))
$f$;
create function pg_temp.line(n int, p_req int, p_supplier int, p_month int, p_line jsonb) returns text language sql as $f$
  select pg_temp.run_as(n, format('select public.session_fee_statement_line_v1(%L, %L, %s, %L, %L)::text', pg_temp.u(101), (t).id, (t).revision,
    pg_temp.u(p_req), p_line)) from (select pg_temp.st(p_supplier, p_month) as t) x
$f$;
create function pg_temp.confirm(n int, p_req int, p_supplier int, p_month int, p_more text default '', p_revision int default null) returns text language sql as $f$
  select pg_temp.run_as(n, format('select public.session_fee_statement_confirm_v1(%L, %L, %s, %L%s)::text', pg_temp.u(101), (t).id,
    coalesce(p_revision, (t).revision), pg_temp.u(p_req), p_more)) from (select pg_temp.st(p_supplier, p_month) as t) x
$f$;
create function pg_temp.link(n int, p_req int, p_supplier int, p_month int, p_bill text, p_accept bigint default null) returns text language sql as $f$
  select pg_temp.run_as(n, format('select public.session_fee_statement_link_invoice_v1(%L, %L, %L, %L, %L)::text', pg_temp.u(101), (t).id,
    p_bill, pg_temp.u(p_req), p_accept)) from (select pg_temp.st(p_supplier, p_month) as t) x
$f$;
-- a bill of [p_supplier] captured by the owner, [p_tax] of it input tax at 20 %; its id
create function pg_temp.bill(p_supplier int, p_ref text, p_gross int, p_tax int default null, p_more jsonb default '{}') returns text language sql as $f$
  select pg_temp.f(pg_temp.run_as(1, format('select public.save_purchase_draft_v1(%L, %L, 0, %L)::text', pg_temp.u(101), gen_random_uuid(),
    jsonb_build_object('kind', 'bill', 'supplier_id', pg_temp.u(p_supplier), 'original_reference', p_ref, 'original_date', pg_temp.m(0),
      'payer_kind', 'unpaid', 'lines', jsonb_build_array(jsonb_build_object('description', 'Fees', 'gross_cents', p_gross)
        || case when p_tax is null then '{}'::jsonb else jsonb_build_object('net_cents', p_gross - p_tax, 'tax_cents', p_tax,
             'tax_rate_percent', 20, 'recoverable_tax_cents', p_tax) end)) || p_more)), 'purchase_id')
$f$;
create function pg_temp.submit(p_bill text) returns text language sql as $f$
  select pg_temp.f(pg_temp.run_as(1, format('select public.submit_purchase_v1(%L, %L, 1, %L)::text', pg_temp.u(101), p_bill, gen_random_uuid())), 'state')
$f$;
create function pg_temp.decide(p_bill text, p_yes boolean) returns text language sql as $f$
  select pg_temp.f(pg_temp.run_as(2, format('select public.decide_purchase_v1(%L, %L, 1, %L, ''said so'', %L)::text', pg_temp.u(101), p_bill, p_yes,
    gen_random_uuid())), 'state')
$f$;
-- the bill statement ([p_supplier], [p_month]) is owed by, and what is owed on supplier [p_supplier] in all: how many payables, how much
create function pg_temp.doc(p_supplier int, p_month int) returns text language sql as $f$
  select (t).document_id::text from (select pg_temp.st(p_supplier, p_month) as t) x
$f$;
create function pg_temp.owed(p_bill text) returns text language sql as $f$
  select count(*) || ' ' || coalesce(sum((public.purchase_obligation_json(o) ->> 'remaining_cents')::bigint), 0)
    from public.purchase_obligations o where o.purchase_id = p_bill::uuid
$f$;
create function pg_temp.bill_state(p_bill text) returns text language sql as $f$
  select state from public.purchase_documents where id = p_bill::uuid
$f$;
-- teacher [p] holds service [p_service] for [p_minutes] from [p_day] at [p_at], where the studio is
create function pg_temp.session(s int, p int, p_service int, p_day date, p_at time, p_minutes int default 60, p_state text default 'completed',
  p_reason text default null) returns void language sql as $f$
  insert into public.sessions (id, workspace_id, service_id, practitioner_id, starts_at, ends_at, capacity, origin, state, state_reason)
  values (pg_temp.u(s), pg_temp.u(101), pg_temp.u(p_service), pg_temp.u(p), (p_day + p_at) at time zone 'Europe/Paris',
          (p_day + p_at) at time zone 'Europe/Paris' + make_interval(mins => p_minutes), 10, 'single', p_state, p_reason)
$f$;
-- the business's books over all the months used here, as the owner reads them
create function pg_temp.books() returns text language sql as $f$
  select pg_temp.run_as(1, format('select public.compute_postings(%L, %L, %L, %L)::text', pg_temp.u(101), pg_temp.u(251), pg_temp.m(7), pg_temp.m(0) + 40))
$f$;
create temp table kept (k text primary key, v text) on commit drop;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'fees975-' || n || '@example.test', '', now(), now(), now()
  from generate_series(1, 8) n;
-- 1 the owner; 2 an admin who captures and approves bills and does not read the finances; 3 Emil and 5 Noor teach here;
-- 4 owns another business; 6 is a customer; 7 and 8 come later
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, role_permissions, feature_flags) values
  (pg_temp.u(101), 'Studio 975', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
   '{"admin": ["managePurchases", "approveExpenses", "recordOutgoingPayments", "manageServices"], "member": []}',
   '{"services": true, "sessions": true, "moneyTab": true, "purchases": true, "sessionFreelanceFees": true}'),
  (pg_temp.u(102), 'Elsewhere 975', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(4), '{}',
   '{"services": true, "sessions": true, "moneyTab": true, "purchases": true, "sessionFreelanceFees": true}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active'), (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, true, 'active'),
  (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, false, 'active'), (pg_temp.u(204), pg_temp.u(102), pg_temp.u(4), true, true, 'active'),
  (pg_temp.u(205), pg_temp.u(101), pg_temp.u(5), false, false, 'active'), (pg_temp.u(206), pg_temp.u(101), pg_temp.u(6), false, false, 'active');
insert into public.sites (id, workspace_id, name, legal_id, country_code, is_default) values
  (pg_temp.u(251), pg_temp.u(101), 'Studio', '73282932000074', 'FR', true);
-- 351 Emil's own business, 352 an agency with two teachers, 353 sells towels; 354 is another business's
insert into public.suppliers (id, workspace_id, supplier_number, name) values
  (pg_temp.u(351), pg_temp.u(101), '1', 'Emil Massage'), (pg_temp.u(352), pg_temp.u(101), '2', 'Yoga Agency'),
  (pg_temp.u(353), pg_temp.u(101), '3', 'Towels'), (pg_temp.u(354), pg_temp.u(102), '1', 'Elsewhere Teacher');
insert into public.services (id, workspace_id, name, price_cents, duration_minutes, offered_as, usual_capacity, delivery) values
  (pg_temp.u(401), pg_temp.u(101), 'Massage', 6000, 60, 'class', 10, 'online'), (pg_temp.u(402), pg_temp.u(101), 'Breath', 3000, 50, 'class', 10, 'online'),
  (pg_temp.u(403), pg_temp.u(102), 'Elsewhere', 3000, 50, 'class', 10, 'online');
insert into public.session_practitioners (id, workspace_id, display_name, member_id) values
  (pg_temp.u(301), pg_temp.u(101), 'Emil', pg_temp.u(203)), (pg_temp.u(302), pg_temp.u(101), 'Noor', pg_temp.u(205)),
  (pg_temp.u(303), pg_temp.u(101), 'Pia', null), (pg_temp.u(304), pg_temp.u(101), 'Owen', null), (pg_temp.u(305), pg_temp.u(102), 'Far', null);
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id)
select pg_temp.u(101), pg_temp.u(p), pg_temp.u(s) from generate_series(301, 304) p, generate_series(401, 402) s
union all select pg_temp.u(102), pg_temp.u(305), pg_temp.u(403);
insert into public.session_practitioner_engagements (id, workspace_id, practitioner_id, kind, valid_from, valid_until) values
  (pg_temp.u(501), pg_temp.u(101), pg_temp.u(301), 'contractor', pg_temp.m(6), null), (pg_temp.u(502), pg_temp.u(101), pg_temp.u(302), 'supplied', pg_temp.m(6), null),
  (pg_temp.u(503), pg_temp.u(101), pg_temp.u(303), 'supplied', pg_temp.m(6), null), (pg_temp.u(504), pg_temp.u(101), pg_temp.u(304), 'employee', pg_temp.m(6), null),
  (pg_temp.u(505), pg_temp.u(102), pg_temp.u(305), 'contractor', pg_temp.m(6), null),
  -- for two days Emil also comes through the agency, so nothing says under which contract a session of those days is given
  (pg_temp.u(506), pg_temp.u(101), pg_temp.u(301), 'supplied', pg_temp.m(2) + 20, pg_temp.m(2) + 22);
insert into public.session_practitioner_engagement_suppliers (engagement_id, workspace_id, supplier_id) values
  (pg_temp.u(501), pg_temp.u(101), pg_temp.u(351)), (pg_temp.u(502), pg_temp.u(101), pg_temp.u(352)), (pg_temp.u(503), pg_temp.u(101), pg_temp.u(352)),
  (pg_temp.u(505), pg_temp.u(102), pg_temp.u(354)), (pg_temp.u(506), pg_temp.u(101), pg_temp.u(352));
insert into public.session_practitioner_engagement_members (engagement_id, workspace_id, member_id) values (pg_temp.u(504), pg_temp.u(101), pg_temp.u(206));

-- ── the rules ───────────────────────────────────────────────────────────────────────────────────────────────────────
create function pg_temp.r(p_engagement int, p_service int, p_basis text, p_amount bigint, p_from date, p_until date default null) returns jsonb language sql as $f$
  select jsonb_build_object('engagement_id', pg_temp.u(p_engagement), 'service_id', pg_temp.u(p_service), 'basis', p_basis, 'amount_minor', p_amount,
                            'valid_from', p_from, 'valid_until', p_until)
$f$;
select is(pg_temp.f(pg_temp.rule(1, 1001, pg_temp.r(501, null, 'session', 2500, pg_temp.m(6))), 'amount_minor'), '2500', 'the owner sets what Emil earns a session');
select is(pg_temp.rule(1, 1001, pg_temp.r(501, null, 'session', 2500, pg_temp.m(6))),
          pg_temp.rule(1, 1001, pg_temp.r(501, null, 'session', 2500, pg_temp.m(6))), 'the same request answers the same rule');
select is(pg_temp.f(pg_temp.rule(1, 1001, pg_temp.r(501, null, 'session', 9900, pg_temp.m(6))), 'x'), 'DKG30 request_changed', 'and is not another rule');
select is(pg_temp.f(pg_temp.rule(1, 1002, pg_temp.r(501, 402, 'hour', 3000, pg_temp.m(6))), 'basis'), 'hour', 'one service is paid by the hour');
select is(pg_temp.f(pg_temp.rule(1, 1003, pg_temp.r(502, null, 'session', 2000, pg_temp.m(6), pg_temp.m(3) + 14)), 'basis'), 'session', 'Noor earns one amount until the middle of a month');
select is(pg_temp.f(pg_temp.rule(1, 1004, pg_temp.r(502, null, 'session', 2400, pg_temp.m(3) + 13)), 'x'), 'DKO18 rule_overlap', 'two rules never run on the same day');
select is(pg_temp.f(pg_temp.rule(1, 1005, pg_temp.r(502, null, 'session', 2400, pg_temp.m(3) + 14)), 'amount_minor'), '2400', 'and more from then on');
select is(pg_temp.f(pg_temp.rule(1, 1006, pg_temp.r(503, null, 'session', 1500, pg_temp.m(6))), 'amount_minor'), '1500', 'Pia has a rule of her own');
select is(pg_temp.f(pg_temp.rule(1, 1007, pg_temp.r(504, null, 'session', 2500, pg_temp.m(6))), 'x'), 'DKO18 engagement_not_freelance', 'an employee earns no fee');
select is(pg_temp.f(pg_temp.rule(1, 1008, pg_temp.r(505, null, 'session', 2500, pg_temp.m(6))), 'x'), 'DKO18 engagement_unknown', 'an engagement of another business is unknown');
select is(pg_temp.f(pg_temp.rule(1, 1009, pg_temp.r(501, 403, 'session', 2500, pg_temp.m(6))), 'x'), 'DKO18 service_unknown', 'and so is its service');
select is(pg_temp.f(pg_temp.rule(1, 1010, pg_temp.r(503, 401, 'session', -1, pg_temp.m(6))), 'x'), 'DKO18 amount', 'a fee is not below zero');
select is(pg_temp.f(pg_temp.rule(1, 1011, pg_temp.r(503, 401, 'day', 1, pg_temp.m(6))), 'x'), 'DKO18 basis', 'a fee is per session or per hour');
select is(pg_temp.f(pg_temp.rule(1, 1012, pg_temp.r(503, 401, 'hour', 1, pg_temp.m(6), pg_temp.m(6))), 'x'), 'DKO18 dates', 'a rule ends after it starts');
select is(pg_temp.rule(2, 1013, pg_temp.r(503, 401, 'hour', 1, pg_temp.m(6))), 'ERR DKN01', 'the right to the purchases alone sets no fee');
select is(pg_temp.rule(3, 1013, pg_temp.r(503, 401, 'hour', 1, pg_temp.m(6))), 'ERR DKN01', 'a teacher sets no fee');
select is(pg_temp.rule(4, 1013, pg_temp.r(503, 401, 'hour', 1, pg_temp.m(6))), 'ERR DKN01', 'nor does somebody of another business');
select is(pg_temp.rule(2, 1001, pg_temp.r(501, null, 'session', 2500, pg_temp.m(6))), 'ERR DKN01', 'the right is asked before a request is answered again');

-- ── the sessions ────────────────────────────────────────────────────────────────────────────────────────────────────
do $do$ begin
  perform pg_temp.session(600 + d, 301, 401, pg_temp.m(3) + d, '10:00') from generate_series(1, 5) d;
  perform pg_temp.session(607, 301, 401, pg_temp.m(3) + 7, '10:00', 60, 'cancelled', 'late');
  perform pg_temp.session(608, 301, 402, pg_temp.m(3) + 8, '10:00', 50);
  perform pg_temp.session(609, 301, 401, pg_temp.m(3) + 9, '10:00', 60, 'cancelled', 'entry_changed');
  -- over midnight at the end of the month, and just after midnight, which is still the month before at Greenwich
  perform pg_temp.session(610, 301, 401, pg_temp.m(2) - 1, '23:20', 45);
  perform pg_temp.session(611, 301, 401, pg_temp.m(2), '00:10', 40);
  -- over since long, its attendance not closed
  perform pg_temp.session(612, 301, 401, pg_temp.m(3) + 11, '10:00', 60, 'scheduled');
  -- Noor before and after her amount changed; a class she gives with Pia; Owen, who is employed
  perform pg_temp.session(621, 302, 401, pg_temp.m(3) + 13, '10:00');
  perform pg_temp.session(622, 302, 401, pg_temp.m(3) + 14, '10:00');
  perform pg_temp.session(623, 302, 401, pg_temp.m(3) + 15, '10:00');
  perform pg_temp.session(624, 304, 401, pg_temp.m(3) + 15, '10:00');
  -- the agency's next month, and the one after
  perform pg_temp.session(631, 303, 401, pg_temp.m(2) + 3, '10:00');
  perform pg_temp.session(632, 303, 401, pg_temp.m(1) + 3, '10:00');
  -- a day Emil has two contracts for
  perform pg_temp.session(641, 301, 401, pg_temp.m(2) + 20, '10:00');
  perform pg_temp.session(642, 301, 401, pg_temp.m(1) + 5, '10:00');
end $do$;
insert into public.session_bookings (id, workspace_id, session_id, member_id, state, cancelled_at, cancelled_late) values
  (pg_temp.u(701), pg_temp.u(101), pg_temp.u(601), pg_temp.u(206), 'attended', null, null),
  (pg_temp.u(702), pg_temp.u(101), pg_temp.u(601), pg_temp.u(205), 'no_show', null, null),
  (pg_temp.u(703), pg_temp.u(101), pg_temp.u(607), pg_temp.u(206), 'cancelled', now(), true);
-- a class given by two: the seam every line is read through answers both
create or replace function public.session_given_by(p_session_id uuid)
returns table (practitioner_id uuid, engagement_id uuid, role text, "position" integer)
language sql stable security definer set search_path to 'public' as $f$
  select s.practitioner_id, s.engagement_id, 'teacher'::text, 0 from public.sessions s where s.id = p_session_id
  union all select '00000000-0000-4000-8000-000097510303'::uuid, '00000000-0000-4000-8000-000097510503'::uuid, 'teacher', 1
   where p_session_id = '00000000-0000-4000-8000-000097510623'
$f$;

insert into kept values ('books0', pg_temp.books());

-- ── proposing ───────────────────────────────────────────────────────────────────────────────────────────────────────
insert into kept values ('p1', pg_temp.propose(1, 1101, 351, 3));
select is(pg_temp.f((select v from kept where k = 'p1'), 'statement.total_minor'), '17500', 'five massages, one paid by the hour and one over midnight are 175.00');
select is((select jsonb_array_length(v::jsonb #> '{statement,lines}') from kept where k = 'p1'), 8, 'on one line each, with the one called off');
select is((select x ->> 'fee_minor' || ' ' || (x ->> 'outcome') || ' ' || (x ->> 'late_cancelled') from kept, jsonb_array_elements(v::jsonb #> '{statement,lines}') x
            where k = 'p1' and x ->> 'session_id' = pg_temp.u(607)::text), '0 called_off 1', 'a late cancellation is a line of zero');
select is((select concat_ws(' ', x ->> 'basis', x ->> 'rate_minor', x ->> 'minutes', x ->> 'fee_minor') from kept, jsonb_array_elements(v::jsonb #> '{statement,lines}') x
            where k = 'p1' and x ->> 'session_id' = pg_temp.u(608)::text), 'hour 3000 50 2500', 'fifty minutes at 30.00 an hour are 25.00, by the rule of the service');
select is((select concat_ws(' ', x ->> 'booked', x ->> 'attended', x ->> 'no_shows') from kept, jsonb_array_elements(v::jsonb #> '{statement,lines}') x
            where k = 'p1' and x ->> 'session_id' = pg_temp.u(601)::text), '2 1 1', 'a line says who came');
select ok((select v like '%' || pg_temp.u(610)::text || '%' and v not like '%' || pg_temp.u(611)::text || '%' from kept where k = 'p1'),
          'the day a session starts on in the studio decides its month');
select is((select v::jsonb #>> '{statement,to_settle,0,reason}' || ' ' || jsonb_array_length(v::jsonb #> '{statement,to_settle}') from kept where k = 'p1'),
          'not_closed 1', 'a session whose attendance is open is listed, not left out');
select is(pg_temp.propose(1, 1101, 351, 3), (select v from kept where k = 'p1'), 'the same request answers the same statement');
select is(pg_temp.f(pg_temp.propose(1, 1102, 351, 3), 'statement'), pg_temp.f((select v from kept where k = 'p1'), 'statement'), 'and so does proposing it again');
select is(pg_temp.f(pg_temp.propose(1, 1103, 354, 3), 'x'), 'DKO18 supplier_unknown', 'a supplier of another business is unknown');
select is(pg_temp.f(pg_temp.propose(1, 1104, 353, 3), 'x'), 'DKO18 supplier_without_teacher', 'a supplier nobody teaches for has no statement');
select is(pg_temp.f(pg_temp.propose(1, 1105, 351, -1), 'x'), 'DKO18 period_future', 'nor has a month to come');
select is(pg_temp.propose(3, 1106, 351, 3), 'ERR DKN01', 'a teacher proposes nothing');
select is(pg_temp.propose(2, 1101, 351, 3), 'ERR DKN01', 'nor does somebody who does not read the finances, a replay included');
select is(pg_temp.run_as(1, format('select public.session_fee_statement_propose_v1(%L, %L, %L, %L)::text', pg_temp.u(101), pg_temp.u(351), pg_temp.m(3), pg_temp.u(1101)),
          '{"client_id": "assistant"}'), 'ERR DKN01', 'an assistant proposes nothing');
select is((select count(*)::int from public.purchase_documents) + (select count(*)::int from public.ledger_entries where workspace_id = pg_temp.u(101)), 0,
          'proposing writes no bill and no entry');
-- the agency: the amount changes on the 15th, and the class of two is two lines
select is(pg_temp.f(pg_temp.propose(1, 1111, 352, 3), 'statement.total_minor'), (2000 + 2400 + 2400 + 1500)::text, 'the amount of the day counts, and two teachers of a class are two lines');
select is((select count(*)::int from public.session_fee_lines where session_id = pg_temp.u(624)), 0, 'a session of an employee is on no statement');

-- ── confirming ──────────────────────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.f(pg_temp.confirm(1, 1201, 351, 3), 'x'), 'DKO18 to_settle', 'a month with an open session is not confirmed unasked');
update public.sessions set state = 'completed' where id = pg_temp.u(612);
select is(pg_temp.f(pg_temp.confirm(1, 1202, 351, 3), 'x'), 'DK409 lines_changed', 'nor is a statement whose sessions changed since it was read');
do $do$ begin perform pg_temp.propose(1, 1107, 351, 3); end $do$;
select is(pg_temp.f(pg_temp.confirm(1, 1203, 351, 3, '', 1), 'x'), 'DK409', 'nor one read at an earlier revision');
select is(pg_temp.confirm(3, 1204, 351, 3), 'ERR DKN01', 'a teacher confirms nothing');
select is(pg_temp.confirm(2, 1204, 351, 3), 'ERR DKN01', 'nor does somebody who does not read the finances');
insert into kept values ('c1', pg_temp.confirm(1, 1204, 351, 3));
select is(pg_temp.f((select v from kept where k = 'c1'), 'statement.document.state') || ' ' || pg_temp.f((select v from kept where k = 'c1'), 'statement.document.origin')
          || ' ' || pg_temp.f((select v from kept where k = 'c1'), 'statement.document.gross_minor'), 'pending generated 20000', 'confirming makes one bill, which waits for a second person');
select is(pg_temp.confirm(1, 1204, 351, 3, '', (select (v::jsonb #>> '{statement,revision}')::int - 1 from kept where k = 'c1')), (select v from kept where k = 'c1'), 'the same request answers the same bill');
select is(pg_temp.f(pg_temp.confirm(1, 1205, 351, 3, '', 1), 'statement.document.purchase_id'), pg_temp.doc(351, 3), 'and so does another one after a lost answer');
select is((select count(*)::int from public.purchase_documents), 1, 'there is one bill');
select is((select concat_ws('|', original_reference, original_date = public.workspace_today(d.workspace_id), (select concat_ws('|', count(*), max(gross_cents), max(tax_cents)) from public.purchase_lines l where l.purchase_id = d.id))
             from public.purchase_documents d), '|t|1|20000', 'it has no invoice reference, the date it was written, one line and no tax');
select is(pg_temp.owed(pg_temp.doc(351, 3)), '0 0', 'nothing is owed before the approval');
select is(pg_temp.f(pg_temp.propose(1, 1108, 351, 3), 'statement.state'), 'confirmed', 'proposing a confirmed statement answers it');
select throws_ok(format('update public.session_fee_lines set fee_minor = 1 where session_id = %L', pg_temp.u(601)), 'DKO18', null, 'its lines are kept');
select throws_ok(format('update public.session_fee_statements set period_start = period_start + 1 where id = %L', (pg_temp.st(351, 3)).id), 'DKO18', null, 'and so is its period');
select is(pg_temp.f(pg_temp.line(1, 1206, 351, 3, '{"kind": "adjustment", "label": "x", "amount_minor": 5}'), 'x'), 'DKO18 statement_confirmed', 'nothing is added to it');
select is(pg_temp.f(pg_temp.rule(1, 1014, pg_temp.r(501, null, 'session', 9900, pg_temp.m(6)) || jsonb_build_object('id', (select id from public.session_fee_rules
            where engagement_id = pg_temp.u(501) and service_id is null))), 'x'), 'DKO18 rule_used', 'and the rule it was made with keeps its amount');
select ok((select v like '%"postings"%' and v = pg_temp.books() from kept where k = 'books0'), 'and the books are the same as before any statement');
select is(pg_temp.decide(pg_temp.doc(351, 3), true), 'approved', 'the second person approves the bill');
select is(pg_temp.owed(pg_temp.doc(351, 3)), '1 20000', 'and the fee is owed once');
do $do$ begin perform pg_temp.propose(1, 1141, 351, 0); end $do$;
select is(pg_temp.f(pg_temp.confirm(1, 1207, 351, 0), 'x'), 'DKO18 period_running', 'a month that runs is not confirmed');
select is(pg_temp.f(pg_temp.run_as(4, format('select public.session_fee_statement_confirm_v1(%L, %L, 1, %L)::text', pg_temp.u(102), (pg_temp.st(351, 0)).id, pg_temp.u(1208))), 'x'),
          'DKO18 statement_unknown', 'a statement of another business is unknown');

-- ── an invoice after an approved and paid bill ──────────────────────────────────────────────────────────────────────
insert into kept values ('pay', pg_temp.run_as(2, format('select public.record_supplier_payment_v1(%L, %L, 5000, %s, %L, %L, ''bank_transfer'', ''wire'')::text',
  pg_temp.u(101), (select id from public.purchase_obligations), (select revision from public.purchase_obligations), gen_random_uuid(), pg_temp.m(0))));
select is(pg_temp.owed(pg_temp.doc(351, 3)), '1 15000', 'a part of it is paid');
insert into kept values ('taxed', pg_temp.bill(351, 'E-1T', 20000, 3333)), ('more', pg_temp.bill(351, 'E-1M', 21000)), ('same', pg_temp.bill(351, 'E-1', 20000)),
                        ('agency', pg_temp.bill(352, 'A-0', 20000)), ('double', pg_temp.bill(351, 'E-1D', 20000));
select is(pg_temp.f(pg_temp.link(1, 1301, 351, 3, (select v from kept where k = 'taxed')), 'x'), 'DKO18 approved_without_tax', 'input tax is not added to what is booked');
select is(pg_temp.f(pg_temp.link(1, 1302, 351, 3, (select v from kept where k = 'more'), 1000), 'x'), 'DKO18 approved_other_amount', 'an approved bill keeps its amount');
select is(pg_temp.f(pg_temp.link(1, 1303, 351, 3, (select v from kept where k = 'agency')), 'x'), 'DKO18 invoice_other_supplier', 'the invoice is the supplier''s own');
select is(pg_temp.submit((select v from kept where k = 'double')) || ' ' || pg_temp.decide((select v from kept where k = 'double'), true), 'pending approved', 'an invoice approved beside it');
select is(pg_temp.f(pg_temp.link(1, 1304, 351, 3, (select v from kept where k = 'double')), 'x'), 'DKO18 two_payables', 'is said to be owed twice, not hidden');
select is(pg_temp.link(3, 1305, 351, 3, (select v from kept where k = 'same')), 'ERR DKN01', 'a teacher links nothing');
select is(pg_temp.link(2, 1305, 351, 3, (select v from kept where k = 'same')), 'ERR DKN01', 'nor does somebody who does not read the finances');
insert into kept values ('books1', pg_temp.books());
insert into kept values ('l1', pg_temp.link(1, 1305, 351, 3, (select v from kept where k = 'same')));
select is(pg_temp.f((select v from kept where k = 'l1'), 'statement.document.origin') || ' ' || pg_temp.f((select v from kept where k = 'l1'), 'statement.invoice.reference')
          || ' ' || pg_temp.f((select v from kept where k = 'l1'), 'statement.difference_minor'), 'generated E-1 0', 'the invoice of the same amount is filed with the approved bill');
select is(pg_temp.bill_state((select v from kept where k = 'same')) || ' ' || pg_temp.owed((select v from kept where k = 'same')) || ' ' || pg_temp.owed(pg_temp.doc(351, 3)),
          'cancelled 0 0 1 15000', 'it is not owed a second time, and the payment stands');
select ok((select v = pg_temp.books() and v <> (select o.v from kept o where o.k = 'books0') from kept where k = 'books1'), 'and the books stay as the approved bill made them');
select is((select original_reference from public.purchase_sources where purchase_id = pg_temp.doc(351, 3)::uuid), 'E-1', 'the bill names it as its evidence');
select is(pg_temp.link(1, 1305, 351, 3, (select v from kept where k = 'same')), (select v from kept where k = 'l1'), 'the same request answers the same');
select is(pg_temp.f(pg_temp.link(1, 1306, 351, 3, (select v from kept where k = 'same')), 'answer'), 'done', 'and so does another one for the same invoice');

-- ── an invoice before the confirmation, and a session settled later ─────────────────────────────────────────────────
insert into kept values ('p2', pg_temp.propose(1, 1121, 351, 2)), ('early', pg_temp.bill(351, 'E-2', 3000, 500));
select is(pg_temp.f((select v from kept where k = 'p2'), 'statement.total_minor') || ' ' || pg_temp.f((select v from kept where k = 'p2'), 'statement.to_settle.0.reason')
          || ' ' || jsonb_array_length((select v::jsonb #> '{statement,to_settle,0,choices}' from kept where k = 'p2')), '2500 no_engagement 2',
          'a session under no engagement is listed as to settle, with the contracts it may be under');
insert into kept values ('d2', pg_temp.link(1, 1321, 351, 2, (select v from kept where k = 'early')));
select is(pg_temp.f((select v from kept where k = 'd2'), 'answer') || ' ' || pg_temp.f((select v from kept where k = 'd2'), 'difference_minor')
          || ' ' || coalesce(pg_temp.doc(351, 2), 'none'), 'difference 500 none', 'an amount that differs is answered, and nothing is linked');
select is(pg_temp.f(pg_temp.link(1, 1322, 351, 2, (select v from kept where k = 'early'), 400), 'answer'), 'difference', 'a decision names the difference it accepts');
select is(pg_temp.f(pg_temp.link(1, 1323, 351, 2, (select v from kept where k = 'early'), 500), 'statement.document.origin'), 'invoice', 'accepted, the invoice is the document');
select is(pg_temp.f(pg_temp.link(1, 1324, 351, 0, (select v from kept where k = 'early')), 'x'), 'DKO18 invoice_linked', 'of one statement');
do $do$ begin perform pg_temp.line(1, 1325, 351, 2, '{"kind": "adjustment", "label": "Travel", "amount_minor": 100}'); end $do$;
select is(pg_temp.f(pg_temp.confirm(1, 1221, 351, 2, ', true'), 'answer') || ' ' || (pg_temp.st(351, 2)).state, 'difference proposed', 'a difference that changed since is asked again');
select is(pg_temp.f(pg_temp.confirm(1, 1221, 351, 2, ', true, 400'), 'statement.document.purchase_id'), (select v from kept where k = 'early'),
          'confirming makes no bill beside the invoice');
select is((select count(*)::int from public.purchase_documents where service_from = pg_temp.m(2)), 0, 'none was generated for that month');
select is(pg_temp.submit((select v from kept where k = 'early')) || ' ' || pg_temp.decide((select v from kept where k = 'early'), true) || ' '
          || pg_temp.owed((select v from kept where k = 'early')), 'pending approved 1 3000', 'the invoice is owed once, by its own approval');
select is(pg_temp.f(pg_temp.link(1, 1326, 351, 2, (select v from kept where k = 'more'), 18400), 'x'), 'DKO18 document_approved', 'an approved invoice is not exchanged');
select is(pg_temp.f(pg_temp.run_as(1, format('select public.session_engagement_set_v1(%L, %L, %L)::text', pg_temp.u(101), pg_temp.u(641), pg_temp.u(501))), 'engagement_id'),
          pg_temp.u(501)::text, 'a session held under no engagement is told the one of its day');
select is(pg_temp.run_as(1, format('select public.session_engagement_set_v1(%L, %L, %L)::text', pg_temp.u(101), pg_temp.u(641), pg_temp.u(506))),
          'ERR DKO01 engagement_frozen', 'and keeps it from then on');
insert into kept values ('p3', pg_temp.propose(1, 1131, 351, 1));
select is((select string_agg(x ->> 'day', ' ' order by x ->> 'day') from kept, jsonb_array_elements(v::jsonb #> '{statement,lines}') x where k = 'p3'),
          (pg_temp.m(2) + 20) || ' ' || (pg_temp.m(1) + 5), 'a session settled after its month was confirmed comes on the next statement');
select is(pg_temp.f(pg_temp.propose(1, 1142, 351, 0), 'statement.total_minor'), '0', 'and on that one alone');

-- ── corrections ─────────────────────────────────────────────────────────────────────────────────────────────────────
create function pg_temp.correct(p_req int, p_month int, p_session int, p_fee int) returns text language sql as $f$
  select pg_temp.line(1, p_req, 351, p_month, jsonb_build_object('kind', 'correction', 'label', 'Agreed', 'fee_minor', p_fee,
    'corrects_line_id', (select id from public.session_fee_lines where session_id = pg_temp.u(p_session) and kind = 'session')))
$f$;
select is(pg_temp.f(pg_temp.correct(1401, 1, 601, 2000), 'statement.total_minor'), '4500', 'a session confirmed at 25.00 and worth 20.00 takes 5.00 off the next statement');
select is(pg_temp.f(pg_temp.correct(1402, 1, 601, 2200), 'statement.total_minor'), '4700', 'corrected again on the same statement, one line says it');
select is(pg_temp.f(pg_temp.correct(1403, 0, 601, 2100), 'x'), 'DKO18 corrected_elsewhere', 'and one statement at a time');
select is(pg_temp.f(pg_temp.correct(1404, 1, 602, 2500), 'x'), 'DKO18 nothing_to_correct', 'what was paid right is not corrected');
select is(pg_temp.f(pg_temp.correct(1405, 1, 642, 2000), 'x'), 'DKO18 line_unknown', 'a session not confirmed yet is not corrected');
select throws_ok(format('insert into public.session_fee_lines (workspace_id, statement_id, kind, session_id, practitioner_id, engagement_id, service_id, day,
  starts_at, minutes, outcome, booked, attended, no_shows, late_cancelled, basis, rate_minor, fee_minor)
  select workspace_id, %L, kind, session_id, practitioner_id, engagement_id, service_id, day, starts_at, minutes, outcome, booked, attended, no_shows,
         late_cancelled, basis, rate_minor, fee_minor from public.session_fee_lines where session_id = %L and kind = ''session''',
  (pg_temp.st(351, 1)).id, pg_temp.u(601)), '23505', null, 'a session is never paid on two statements');
select is(pg_temp.f(pg_temp.line(1, 1406, 351, 1, '{"kind": "adjustment", "label": "Back", "amount_minor": -9000}'), 'statement.total_minor'), '-4300', 'an adjustment may take off');
select is(pg_temp.f(pg_temp.confirm(1, 1231, 351, 1), 'x'), 'DKO18 negative_total', 'a statement claims no money back');
select is(pg_temp.f(pg_temp.line(1, 1407, 351, 1, jsonb_build_object('remove', true, 'id', (select id from public.session_fee_lines where label = 'Back'))), 'statement.total_minor'),
          '4700', 'an adjustment is taken back');
select is(pg_temp.f(pg_temp.line(1, 1408, 352, 3, jsonb_build_object('kind', 'adjustment', 'label', 'x', 'amount_minor', 5, 'practitioner_id', pg_temp.u(304))), 'x'),
          'DKO18 teacher_unknown', 'an adjustment is about a teacher of the supplier');
-- the approver turns the bill down: nothing is owed, and the bill is made again when asked
do $do$ begin perform pg_temp.confirm(1, 1232, 351, 1); perform pg_temp.decide(pg_temp.doc(351, 1), false); end $do$;
insert into kept values ('turned', pg_temp.doc(351, 1));
select is(pg_temp.f(pg_temp.confirm(1, 1233, 351, 1), 'statement.document.state'), 'rejected', 'a bill turned down is answered as such');
select ok(pg_temp.f(pg_temp.confirm(1, 1234, 351, 1, ', false, null, true'), 'statement.document.state') = 'pending'
          and pg_temp.doc(351, 1) <> (select v from kept where k = 'turned'), 'and is made again when somebody asks for it');
select is(pg_temp.f(pg_temp.correct(1409, 0, 601, 2200), 'x'), 'DKO18 nothing_to_correct', 'a confirmed correction counts');
select is(pg_temp.f(pg_temp.correct(1410, 0, 601, 2500), 'statement.total_minor'), '300', 'and may itself be put right later');

select is(pg_temp.f(pg_temp.link(1, 1331, 351, 0, (select v from kept where k = 'more'), 20700), 'statement.document.reference') || ' '
          || pg_temp.f(pg_temp.link(1, 1332, 351, 0, (select v from kept where k = 'taxed'), 19700), 'statement.document.reference'), 'E-1M E-1T',
          'an invoice linked by mistake is exchanged while it is not approved');
select is(pg_temp.bill_state((select v from kept where k = 'more')), 'draft', 'and stays the bill it was');

-- ── an invoice while the bill waits, after a credit note, and with "await" ──────────────────────────────────────────
insert into kept values ('c4', pg_temp.confirm(1, 1241, 352, 3)), ('a1', pg_temp.bill(352, 'A-1', 8300, 1383));
insert into kept values ('g4', pg_temp.doc(352, 3));
select is(pg_temp.f(pg_temp.link(1, 1341, 352, 3, (select v from kept where k = 'a1')), 'statement.document.origin') || ' ' || pg_temp.bill_state((select v from kept where k = 'g4')),
          'invoice cancelled', 'an invoice that comes before the approval replaces the bill');
select is(pg_temp.decide((select v from kept where k = 'g4'), true), 'DKD01', 'which nobody can approve any more');
select is(pg_temp.submit((select v from kept where k = 'a1')) || pg_temp.decide((select v from kept where k = 'a1'), true) || pg_temp.owed((select v from kept where k = 'a1')),
          'pendingapproved1 8300', 'the invoice is what is owed, with its own tax');
do $do$ begin perform pg_temp.propose(1, 1151, 352, 2); perform pg_temp.confirm(1, 1251, 352, 2, ', true'); perform pg_temp.decide(pg_temp.doc(352, 2), true); end $do$;
insert into kept values ('g5', pg_temp.doc(352, 2)), ('a2', pg_temp.bill(352, 'A-2', 1500, 250));
insert into kept values ('cn', pg_temp.bill(352, 'A-2C', 1500, null, jsonb_build_object('kind', 'credit_note', 'original_document_id', (select v from kept where k = 'g5'))));
select is(pg_temp.f(pg_temp.link(1, 1351, 352, 2, (select v from kept where k = 'a2')), 'x'), 'DKO18 approved_without_tax', 'an invoice with input tax waits');
select is(pg_temp.f(pg_temp.run_as(2, format('select public.apply_supplier_credit_note_v1(%L, %L, 1, %L)::text', pg_temp.u(101), (select v from kept where k = 'cn'), gen_random_uuid())), 'state'),
          'approved', 'until a credit note gives the bill back');
select is(pg_temp.f(pg_temp.link(1, 1352, 352, 2, (select v from kept where k = 'a2')), 'statement.document.purchase_id') = (select v from kept where k = 'a2')
          and pg_temp.owed((select v from kept where k = 'g5')) = '1 0', true, 'then the invoice takes its place and nothing is left owed on the bill');
insert into public.setting_values (scope, workspace_id, key, value) values ('workspace', pg_temp.u(101), 'sessions.fee_on_confirm', '"await"');
do $do$ begin perform pg_temp.propose(1, 1161, 352, 1); end $do$;
select is(coalesce(pg_temp.f(pg_temp.confirm(1, 1261, 352, 1), 'statement.document'), 'none') || ' ' || (pg_temp.st(352, 1)).state, 'none confirmed', 'where the invoice is awaited, confirming makes no bill');
insert into kept values ('a3', pg_temp.bill(352, 'A-3', 1500));
select is(pg_temp.f(pg_temp.link(1, 1361, 352, 1, (select v from kept where k = 'a3')), 'statement.document.origin'), 'invoice', 'and the invoice that comes is the bill');

-- ── who reads ───────────────────────────────────────────────────────────────────────────────────────────────────────
create function pg_temp.mine(n int, p_claims jsonb default '{}') returns text language sql as $f$
  select pg_temp.run_as(n, format('select jsonb_build_object(''s'', public.session_fee_my_statements_v1(%L))::text', pg_temp.u(101)), p_claims)
$f$;
select is((select string_agg(x ->> 'total_minor', ' ' order by x ->> 'period_start') from jsonb_array_elements(pg_temp.mine(3)::jsonb -> 's') x), '20000 2600 4700',
          'Emil reads his confirmed statements, not the one proposed');
select is((select string_agg(distinct l ->> 'practitioner_name', ',') || ' ' || max(x ->> 'total_minor') from jsonb_array_elements(pg_temp.mine(5)::jsonb -> 's') x,
            jsonb_array_elements(x -> 'lines') l), 'Noor 6800', 'Noor reads her own lines and their sum, nothing of Pia or the agency');
select is((select string_agg(k, ',' order by k) from jsonb_object_keys(pg_temp.mine(5)::jsonb #> '{s,0}') k), 'confirmed_at,currency,id,lines,period_end,period_start,total_minor',
          'and no figure of the studio');
select is(pg_temp.f(pg_temp.mine(6), 's'), '[]', 'a customer has none');
update public.session_practitioners set member_id = pg_temp.u(206) where id = pg_temp.u(302);
select is(pg_temp.f(pg_temp.mine(6), 's') || jsonb_array_length(pg_temp.mine(5)::jsonb -> 's'), '[]1', 'whoever takes over a teacher''s entry reads nothing stated for the one before');
update public.session_practitioners set member_id = pg_temp.u(205) where id = pg_temp.u(302);
-- a statement stays with the person it was confirmed for: Pia teaches without an account, 7 gets one and leaves, 8 comes after
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values
  (pg_temp.u(207), pg_temp.u(101), pg_temp.u(7), false, false, 'active'), (pg_temp.u(208), pg_temp.u(101), pg_temp.u(8), false, false, 'active');
create function pg_temp.pia() returns int language sql as $f$
  select count(distinct t.id)::int from public.session_fee_lines l join public.session_fee_statements t on t.id = l.statement_id
   where l.practitioner_id = pg_temp.u(303) and t.state = 'confirmed'
$f$;
select ok(pg_temp.pia() > 0 and not exists (select 1 from public.session_fee_lines where practitioner_id = pg_temp.u(303) and (owner_known or member_id is not null)),
          'a statement of a teacher without an account waits for their first one');
-- person [p_by] names 7 as Pia's account
create function pg_temp.pia_is_7(p_by int) returns void language plpgsql as $f$
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(p_by), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  perform set_config('deskilo.role_link', 'on', true);
  update public.session_practitioners set member_id = pg_temp.u(207) where id = pg_temp.u(303);
  perform set_config('deskilo.role_link', '', true);
  perform set_config('request.jwt.claims', '', true);
end $f$;
-- 7 names themself: what they read then; the link is undone again
create function pg_temp.named_by_themself() returns text language plpgsql as $f$
declare v text;
begin
  perform pg_temp.pia_is_7(7);
  v := (select right(member_id::text, 3) from public.session_practitioners where id = pg_temp.u(303)) || ' ' || pg_temp.f(pg_temp.mine(7), 's');
  raise exception 'undone';
exception when raise_exception then
  return v;
end $f$;
select is(pg_temp.named_by_themself(), '207 []', 'an account somebody gives themself reads the statements confirmed from then on');
select pg_temp.pia_is_7(1);
select is(jsonb_array_length(pg_temp.mine(7)::jsonb -> 's'), pg_temp.pia(), 'the first account reads what was confirmed before it');
update public.session_practitioners set member_id = pg_temp.u(208) where id = pg_temp.u(303);
select is(pg_temp.f(pg_temp.mine(8), 's') || (jsonb_array_length(pg_temp.mine(7)::jsonb -> 's') = pg_temp.pia()), '[]true', 'a second one reads none of it, and the first still does');
update public.session_practitioners set member_id = pg_temp.u(207) where id = pg_temp.u(303);
delete from public.members where id = pg_temp.u(207);
select is((select member_id is null and had_account from public.session_practitioners where id = pg_temp.u(303)), true, 'the member gone, the entry keeps that it had an account');
update public.session_practitioners set member_id = pg_temp.u(208) where id = pg_temp.u(303);
select is(pg_temp.f(pg_temp.mine(8), 's'), '[]', 'and whoever is named next reads nothing stated before');
select is(jsonb_array_length(pg_temp.run_as(1, format('select public.session_fee_statements_v1(%L, null, %L)::text', pg_temp.u(101), pg_temp.u(352)))::jsonb -> 'statements')
          >= pg_temp.pia(), true, 'the business reads every statement as before');
update public.session_practitioners set member_id = null where id = pg_temp.u(303);
select is(pg_temp.mine(4), 'ERR DKN01', 'somebody of another business reads none');
select is(pg_temp.mine(3, '{"client_id": "assistant"}'), 'ERR DKN01', 'nor does an assistant');
select is((select string_agg(pg_temp.run_as(3, 'select count(*)::text from public.' || x), ' ') from unnest(array['session_fee_rules', 'session_fee_statements', 'session_fee_lines']) x),
          '0 0 0', 'the tables show a teacher nothing');
select is(pg_temp.run_as(1, 'select count(*)::text from public.session_fee_lines', '{"client_id": "assistant"}'), '0', 'nor an assistant of the owner');
select ok(pg_temp.run_as(1, 'select count(*)::text from public.session_fee_lines')::int > 10, 'whoever reads the finances reads them');
select is(pg_temp.run_as(1, 'update public.session_fee_rules set amount_minor = 1'), 'ERR 42501', 'and writes them through the commands alone');
create function pg_temp.desk(n int, p_claims jsonb default '{}') returns text language sql as $f$
  select pg_temp.run_as(n, format('select public.session_fee_statements_v1(%L, %L)::text', pg_temp.u(101), pg_temp.m(3) + 5), p_claims)
$f$;
select is((select jsonb_array_length(v::jsonb -> 'statements') || ' ' || jsonb_array_length(v::jsonb -> 'suppliers') from (select pg_temp.desk(1) as v) x), '2 2',
          'the desk reads the month and the suppliers a statement can be made for');
select is(pg_temp.desk(3) || pg_temp.desk(2) || pg_temp.desk(4) || pg_temp.desk(1, '{"client_id": "assistant"}'), 'ERR DKN01ERR DKN01ERR DKN01ERR DKN01', 'nobody else does');
select is(jsonb_array_length(pg_temp.run_as(1, format('select public.session_fee_rules_v1(%L, %L)::text', pg_temp.u(101), pg_temp.u(301)))::jsonb), 2, 'the rules of one teacher');
select is(pg_temp.run_as(3, format('select public.session_fee_rules_v1(%L)::text', pg_temp.u(101))), 'ERR DKN01', 'which a teacher does not read there');

-- ── a rule taken back, the feature off, the business gone ───────────────────────────────────────────────────────────
select is(pg_temp.f(pg_temp.rule(1, 1015, jsonb_build_object('remove', true, 'id', (select id from public.session_fee_rules where engagement_id = pg_temp.u(501) and service_id = pg_temp.u(402)))), 'x'),
          'DKO18 rule_used', 'a rule a statement was made with is ended, not removed');
do $do$ begin perform pg_temp.rule(1, 1016, pg_temp.r(503, 402, 'session', 100, pg_temp.m(0))); end $do$;
select is(pg_temp.f(pg_temp.rule(1, 1017, jsonb_build_object('remove', true, 'id', (select id from public.session_fee_rules where engagement_id = pg_temp.u(503) and service_id = pg_temp.u(402)))), 'removed'),
          'true', 'one nothing was made with goes');
update public.workspaces set feature_flags = feature_flags || '{"purchases": false}' where id = pg_temp.u(101);
select is(split_part(pg_temp.propose(1, 1191, 351, 3), ' ', 1), 'ERR', 'without the supplier bills no fee is proposed');
update public.workspaces set feature_flags = feature_flags || '{"purchases": true, "sessionFreelanceFees": false}' where id = pg_temp.u(101);
select is(split_part(pg_temp.propose(1, 1191, 351, 3), ' ', 1) || pg_temp.mine(3), 'ERRERR DKN01', 'nor while the feature is off');

alter table public.members disable trigger members_protect_last_owner;
do $do$ begin
  insert into public.sessions (id, workspace_id, service_id, practitioner_id, starts_at, ends_at, capacity, origin, state)
  values (pg_temp.u(691), pg_temp.u(102), pg_temp.u(403), pg_temp.u(305), pg_temp.m(1) + time '12:00', pg_temp.m(1) + time '13:00', 5, 'single', 'completed');
  perform pg_temp.run_as(4, format('select public.session_fee_rule_save_v1(%L, %L, %L)::text', pg_temp.u(102), pg_temp.u(1901), pg_temp.r(505, null, 'session', 700, pg_temp.m(6))));
  perform pg_temp.run_as(4, format('select public.session_fee_statement_propose_v1(%L, %L, %L, %L)::text', pg_temp.u(102), pg_temp.u(354), pg_temp.m(1), pg_temp.u(1902)));
  perform pg_temp.run_as(4, format('select public.session_fee_statement_confirm_v1(%L, %L, %s, %L)::text', pg_temp.u(102), (t).id, (t).revision, pg_temp.u(1903))) from (select pg_temp.st(354, 1) as t) x;
end $do$;
select is((pg_temp.st(354, 1)).state, 'confirmed', 'the other business confirms a statement of its own');
select lives_ok(format('delete from public.workspaces where id = %L', pg_temp.u(102)), 'and is deleted with it');

select * from finish();
rollback;
