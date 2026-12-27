-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Two joined records (1439) where money arrives and customers are named: a payment of one settles an invoice of the other, one
-- transfer pays both, an online payment is opened over both, the figures count one customer, and what is kept or left to pay of
-- a deposit finds its customer. The record that goes has the smaller id, so that a list that takes the first one is seen.
begin;
select plan(40);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00001439' || lpad(n::text, 4, '0'))::uuid;
$$;
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'join-money-' || n || '@example.test', '', now(), now(), now()
  from generate_series(1, 2) n;
-- 101 the studio, 102 the business whose VAT number both records carry
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, vat_regime, vat_id, legal_id,
                               street, city, postal_code, address, default_locale)
select pg_temp.u(100 + n), 'Studio ' || n, 'FR', 'EUR', 'Europe/Paris', pg_temp.u(n),
       '{"billingCustomers": true, "invoicing": true, "standaloneInvoicing": true, "invoiceCreditNotes": true, "moneyTab": true, "bankImport": true, "onlinePayments": true, "workspaceStatus": true, "services": true, "sessions": true, "sessionAppointments": true, "purchasing": true, "suppliers": true}',
       'vat_registered', case n when 1 then 'FR83404833048' else 'FR40303265045' end, '30326504500014', '4 avenue de Castelnau', 'Pézenas', '34120',
       '4 avenue de Castelnau, 34120 Pézenas', 'fr' from generate_series(1, 2) n;
update public.workspaces set vat_regime_confirmed_at = now() where id = pg_temp.u(101);
-- a match stands at once
delete from public.validation_policies where workspace_id = pg_temp.u(101);
update public.profiles set display_name = 'Owner', street = '1 rue X', postal_code = '75001', city = 'Paris', country_code = 'FR' where id = pg_temp.u(1);
-- 201 the owner; 301 goes, 302 stays; 303 another customer
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at) values (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01');
insert into public.members (id, workspace_id, status) select pg_temp.u(n), pg_temp.u(101), 'customer' from generate_series(301, 303) n;
insert into public.billing_parties (member_id, workspace_id, first_name, last_name, company, vat_id, street, postal_code, city, country_code)
select pg_temp.u(n), pg_temp.u(101), 'Sophie', 'Martin', 'Martin SARL', case when n < 303 then 'FR40303265045' else '' end, '1 rue Haute', '69001', 'Lyon', 'FR'
  from generate_series(301, 303) n;

-- An invoice [p_no] over [p_cents] of the record [m] for a month, which has one invoice of a customer.
create function pg_temp.invoice(m int, p_no text, p_cents int, p_month text) returns void language sql as $$
  insert into public.invoices (workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency, member_name, workspace_name,
                               issuer_name, signature, issued_at, period, kind, due_on, vat_totals)
  values (pg_temp.u(101), pg_temp.u(m), pg_temp.u(201), p_no, 'Goods', '[]'::jsonb, p_cents, 'EUR', 'Martin ' || m, 'Studio 1', 'Owner', 'sig',
          '2026-01-05 12:00+01', p_month, 'full', '2026-01-20',
          jsonb_build_array(jsonb_build_object('percent', 0, 'category', 'O', 'gross_cents', p_cents, 'net_cents', p_cents, 'vat_cents', 0)));
$$;
select pg_temp.invoice(m, no, c, '2025-' || mo) from (values (301, 'G-1', 4000, '09'), (302, 'S-1', 5000, '09'), (301, 'G-2', 3000, '10'), (302, 'S-2', 2000, '10'), (301, 'G-3', 1500, '11'),
  (302, 'S-3', 2500, '11'), (301, 'G-4', 600, '12'), (303, 'O-1', 7000, '12')) x(m, no, c, mo);
create function pg_temp.inv(p_no text) returns uuid language sql as $$ select id from public.invoices where number = p_no and workspace_id = pg_temp.u(101) $$;
create function pg_temp.due(p_no text) returns bigint language sql as $$ select public.invoice_still_due_cents(pg_temp.inv(p_no))::bigint $$;
-- a payment written for the record that goes, and three movements of the bank: 1 is that payment, 2 and 3 are not known yet
insert into public.ledger_entries (id, workspace_id, member_id, kind, category, amount_cents, description, period, allocation_mode)
values (pg_temp.u(701), pg_temp.u(101), pg_temp.u(301), 'credit', 'payment', 5000, 'Transfer', '2026-01', 'explicit');
insert into public.bank_statements (id, workspace_id, format, account, currency, source_sha256, period_from, period_to)
values (pg_temp.u(710), pg_temp.u(101), 'camt053', 'FR7630006000011234567890189', 'EUR', repeat('c', 64), '2026-01-01', '2026-01-31');
insert into public.bank_statement_lines (id, statement_id, workspace_id, account, position, booking_date, value_date, amount_cents, currency,
                                         transaction_id, reference, line_hash, payment_ledger_id)
select pg_temp.u(710 + n), pg_temp.u(710), pg_temp.u(101), 'FR7630006000011234567890189', n, '2026-01-21', '2026-01-21', c, 'EUR', 'JM' || n, 'RF' || n,
       lpad(n::text, 64, '6'), case n when 1 then pg_temp.u(701) end from (values (1, 5000), (2, 4000), (3, 5000)) x(n, c);
insert into public.suppliers (id, workspace_id, supplier_number, name) values (pg_temp.u(720), pg_temp.u(101), 'S-1', 'Martin SARL');
insert into public.usage_records (workspace_id, member_id, period, reserved_from, reserved_to, counted_minutes, reserved_minutes)
select pg_temp.u(101), pg_temp.u(n), '2026-01', '2026-01-05 09:00+01', '2026-01-05 10:00+01', 60, 60 from generate_series(301, 303) n;

-- One call as person [n]: the answer, or the code with what was said.
create function pg_temp.q(p_sql text, n int default 1) returns jsonb language plpgsql as $$
declare v jsonb; v_detail text; begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(n), 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', pg_temp.u(n)::text, true);
  execute p_sql into v; return v;
exception when others then get stacked diagnostics v_detail = pg_exception_detail;
  return jsonb_build_object('code', sqlstate, 'detail', v_detail, 'said', sqlerrm);
end $$;
create function pg_temp.quality() returns jsonb language sql as $$
  select pg_temp.q(format('select public.kpi_customer_quality(%L, ''2025-09'', ''2026-01'')', pg_temp.u(101)));
$$;
create function pg_temp.partner() returns text language sql as $$
  select string_agg(coalesce(x ->> 'member', x ->> 'said'), ',') from jsonb_path_query(pg_temp.q(format('select public.supplier_party_members_v1(%L)', pg_temp.u(101))), '$[*]') x;
$$;
create function pg_temp.match(p_line int, p_no text) returns jsonb language sql as $$
  select pg_temp.q(format('select public.match_bank_line_v1(%L, %L, ''exact'')', pg_temp.u(710 + p_line), pg_temp.inv(p_no)));
$$;
create function pg_temp.used(p_from text) returns int language sql as $$
  select count(*)::int from jsonb_array_elements(pg_temp.q(format('select public.%I(%L, ''2026-01'', %L)', p_from, pg_temp.u(101), pg_temp.u(302))) -> 'records');
$$;
-- Whom a search for the clients called Martin finds; the operation of an assistant asks the same function.
create function pg_temp.found() returns text language sql as $$
  select string_agg(x ->> 'member_id', ',') from jsonb_array_elements(pg_temp.q(format('select public.session_clients_core(%L, ''Martin'')', pg_temp.u(101)))) x where x ->> 'member_id' <> pg_temp.u(303)::text;
$$;

-- ── before: two customers ──
select is(pg_temp.q(format('select public.supplier_party_link_v1(%L, %L)', pg_temp.u(720), pg_temp.u(301))) ->> 'changed', 'true', 'before: a supplier is linked to the person of the one that will go');
select is(pg_temp.match(1, 'S-1') ->> 'code', 'DKB02', 'before: a payment of one settles no invoice of the other');
select is(pg_temp.quality() #>> '{concentration,customers}', '3', 'before: the figures count three customers');
select is(pg_temp.q(format('select public.business_link_match(''customer'', %L, %L)', pg_temp.u(101), pg_temp.u(102))) ->> 'id', pg_temp.u(301)::text, 'before: the business is known as the first of the two');
select is(pg_temp.partner(), pg_temp.u(301)::text, 'before: its page names that customer');
select is(pg_temp.used('usage_records_read_v1'), 1, 'before: each has its own use');

-- a deposit for an appointment of a customer, booked at the desk: 304 for the one that is kept, 305 for the one that is paid out
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, active, valid_from)
values (pg_temp.u(601), pg_temp.u(101), 'Normal 20 %', 20, 'S', true, true, '2000-01-01') on conflict do nothing;
insert into public.services (id, workspace_id, name, price_cents, vat_rate_id, duration_minutes, offered_as, usual_capacity, room_kind, delivery,
                             session_buffer_after_minutes, session_step_minutes, session_deposit_percent)
values (pg_temp.u(602), pg_temp.u(101), 'Massage', 6000, pg_temp.u(601), 60, 'appointment', 1, 'treatment', 'on_site', 15, 30, 25);
insert into public.session_rooms (id, workspace_id, name, kind, capacity) values (pg_temp.u(603), pg_temp.u(101), 'Cabin', 'treatment', 1);
insert into public.session_practitioners (id, workspace_id, display_name) values (pg_temp.u(604), pg_temp.u(101), 'Ana');
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id) values (pg_temp.u(101), pg_temp.u(604), pg_temp.u(602));
create function pg_temp.at(p_hh text) returns timestamptz language sql stable as $$
  select ((now() at time zone 'Europe/Paris')::date + 3 + p_hh::time) at time zone 'Europe/Paris';
$$;
insert into public.session_practitioner_hours (workspace_id, practitioner_id, weekday, on_date, starts, ends, available)
select pg_temp.u(101), pg_temp.u(604), extract(isodow from pg_temp.at('09:00') at time zone 'Europe/Paris')::int, null, '09:00', '13:00', true;
insert into public.members (id, workspace_id, status) select pg_temp.u(n), pg_temp.u(101), 'customer' from generate_series(304, 307) n;
insert into public.billing_parties (member_id, workspace_id, first_name, last_name, street, postal_code, city, country_code)
select pg_temp.u(n), pg_temp.u(101), 'Ines', 'Case', '1 rue Haute', '69001', 'Lyon', 'FR' from generate_series(304, 307) n;
create function pg_temp.book(m int, p_hh text) returns jsonb language sql as $$
  select pg_temp.q(format('select to_jsonb(x) from (select public.book_appointment_once(%L, %L, %L, %L, %L, %L)) x', pg_temp.u(101), gen_random_uuid(), pg_temp.u(602), pg_temp.u(604), pg_temp.at(p_hh), pg_temp.u(m)));
$$;
create temp table deposits as select k, m, pg_temp.book(m, hh) as said, null::uuid as id from (values ('kept', 304, '09:00'), ('rest', 305, '11:00')) x(k, m, hh);
select is((select string_agg(said ->> 'said', ',') from deposits), null, 'the desk books two appointments with a deposit');
update deposits x set id = d.id from public.session_deposits d join public.session_bookings b on b.id = d.booking_id where b.member_id = pg_temp.u(x.m);
insert into public.invoice_matches (workspace_id, invoice_id, paid_cents, resolution, status)
select pg_temp.u(101), d.invoice_id, 1500, 'exact', 'confirmed' from public.session_deposits d join deposits x on x.id = d.id;
-- both appointments are over, and nobody has said yet whether the person came: they stay with the record that booked them
update public.sessions s set starts_at = now() - interval '2 hours' - k.n * interval '3 hours', ends_at = now() - interval '1 hour' - k.n * interval '3 hours'
  from (select session_id, row_number() over (order by session_id) as n from public.session_deposits d join deposits x on x.id = d.id) k where s.id = k.session_id;

-- ── joined ──
create function pg_temp.joins(p_stays int, p_goes int) returns text language sql as $$
  select pg_temp.q(format('select public.records_join_v1(%1$L, %2$L, %3$L, public.records_join_preview_v1(%1$L, %2$L, %3$L) -> ''one_stays'' ->> ''revision'', gen_random_uuid())',
                          pg_temp.u(101), pg_temp.u(p_stays), pg_temp.u(p_goes))) ->> 'detail';
$$;
select is(pg_temp.joins(302, 301), null, 'the two are joined');
select is(pg_temp.match(1, 'S-1') ->> 'said', null, 'the payment of the record that went settles an invoice of the one that stays');
select is(pg_temp.due('S-1'), 0::bigint, 'and it is paid');
select is(pg_temp.match(2, 'G-1') ->> 'said', null, 'a transfer that is not known yet settles an invoice of the record that went');
select is((select l.member_id from public.bank_statement_lines b join public.ledger_entries l on l.id = b.payment_ledger_id where b.id = pg_temp.u(712)), pg_temp.u(302), 'its payment is written for the record that stays');
select is(pg_temp.q(format('select public.allocate_bank_line_v1(%L, %L::jsonb, '''', gen_random_uuid())', pg_temp.u(713),
            jsonb_build_array(jsonb_build_object('invoice_id', pg_temp.inv('G-2'), 'amount_cents', 3000, 'due_cents', 3000),
              jsonb_build_object('invoice_id', pg_temp.inv('S-2'), 'amount_cents', 2000, 'due_cents', 2000)))) ->> 'said', null, 'one transfer pays an invoice of each');
select is(pg_temp.due('G-2') + pg_temp.due('S-2'), 0::bigint, 'both are paid');
select is((select count(*)::int || ' ' || min(member_id::text) from public.ledger_entries where workspace_id = pg_temp.u(101) and category = 'payment' and amount_cents = 5000 and id <> pg_temp.u(701)), '1 ' || pg_temp.u(302), 'by one payment of the record that stays');
select is(pg_temp.q(format('select to_jsonb(x) from (select status, reused from public.open_payment_intent(%L, %L, ''paypal'', ''2025-11'', 4000, ''EUR'', gen_random_uuid(), array[%L, %L]::uuid[])) x',
            pg_temp.u(101), pg_temp.u(302), pg_temp.inv('G-3'), pg_temp.inv('S-3'))), '{"reused": false, "status": "created"}'::jsonb, 'an online payment is opened over an invoice of each');
select is(pg_temp.q(format('select to_jsonb(x) from (select status from public.open_payment_intent(%L, %L, ''paypal'', ''2025-12'', 7600, ''EUR'', gen_random_uuid(), array[%L, %L]::uuid[])) x',
            pg_temp.u(101), pg_temp.u(302), pg_temp.inv('G-4'), pg_temp.inv('O-1'))) ->> 'code', 'DKC02', 'but not over that of another customer');
select is(pg_temp.used('usage_records_read_v1'), 2, 'the use of both is listed for the one that stays');
select is(pg_temp.used('usage_records_for'), 2, 'in the list that writes what is missing as well');
select is((pg_temp.quality() -> 'concentration') - array['rows', 'debtor_rows', 'debtors', 'open_minor', 'top_open_minor'], '{"customers": 2, "net_minor": "25600", "top_count": 5, "net_unknown": 0, "top_net_minor": "25600"}'::jsonb, 'the figures count one customer for the two, each amount once');
select is(pg_temp.quality() #>> '{concentration,rows,0,minor}', '18600', 'who comes first with what both bought');
select is(pg_temp.quality() #>> '{concentration,debtors}', '2', 'and owes as one');
select is(pg_temp.q(format('select public.business_link_match(''customer'', %L, %L)', pg_temp.u(101), pg_temp.u(102))) ->> 'id', pg_temp.u(302)::text, 'the business is known as the record that stays');
select is(pg_temp.partner(), pg_temp.u(302)::text, 'the supplier is the person of the one that stays');
select is(pg_temp.found(), pg_temp.u(302)::text, 'and is found once among the clients, by an assistant as well');

-- ── what is kept of a deposit, and what is left to pay ──
select is(pg_temp.joins(306, 304), null, 'the one whose deposit will be kept is joined');
select is(pg_temp.joins(307, 305), null, 'and the one who still has the rest to pay');
do $$ declare b uuid; begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(1), 'role', 'authenticated')::text, true);
  insert into public.setting_values (scope, workspace_id, key, value) values ('workspace', pg_temp.u(101), 'sessions.kept_deposit_treatment', '"indemnity"'::jsonb);
  select booking_id into b from public.session_deposits where id = (select id from deposits where k = 'kept');
  update public.session_bookings set state = 'no_show' where id = b;
  select booking_id into b from public.session_deposits where id = (select id from deposits where k = 'rest');
  update public.session_bookings set state = 'attended', checked_in_at = now(), checked_in_via = 'roster' where id = b;
  update public.sessions set state = 'completed' where id in (select session_id from public.session_deposits d join deposits x on x.id = d.id);
end $$;
select is((select concat_ws(' ', d.outcome, d.outcome_problem) from public.session_deposits d join deposits x on x.id = d.id where x.k = 'kept'), 'indemnity', 'the person did not come: the deposit is kept');
select is((select array[c.member_id, i.member_id] from public.session_deposits d join deposits x on x.id = d.id join public.invoices c on c.id = d.credit_note_id join public.invoices i on i.id = d.indemnity_invoice_id
            where x.k = 'kept'), array[pg_temp.u(304), pg_temp.u(304)], 'its credit note and what is kept name the customer of the deposit');
select is((select concat_ws(' ', d.outcome, d.outcome_problem) from public.session_deposits d join deposits x on x.id = d.id where x.k = 'rest'), 'applied', 'the person came: the deposit counts towards the price');
select is((select i.member_id::text || ' ' || i.total_cents from public.session_deposits d join deposits x on x.id = d.id join public.invoices i on i.id = d.remainder_invoice_id where x.k = 'rest'),
          pg_temp.u(307) || ' 4500', 'the rest is invoiced to the record that stays');
select is((select sum(amount_cents)::bigint from public.customer_statement_items(pg_temp.u(101), pg_temp.u(307), 'infinity')), 4500::bigint, 'whose statement holds the deposit, its payment and the rest');

-- ── a class and a course that were attended and are still owed ──
insert into public.members (id, workspace_id, status) select pg_temp.u(n), pg_temp.u(101), 'customer' from generate_series(308, 309) n;
insert into public.billing_parties (member_id, workspace_id, first_name, last_name, street, postal_code, city, country_code)
select pg_temp.u(n), pg_temp.u(101), 'Lena', 'Owed', '1 rue Haute', '69001', 'Lyon', 'FR' from generate_series(308, 309) n;
insert into public.services (id, workspace_id, name, price_cents, vat_rate_id, duration_minutes, offered_as, usual_capacity, delivery)
values (pg_temp.u(610), pg_temp.u(101), 'Yoga', 2000, pg_temp.u(601), 60, 'class', 12, 'on_site');
insert into public.session_rooms (id, workspace_id, name, kind, capacity) values (pg_temp.u(611), pg_temp.u(101), 'Hall', 'yoga', 12);
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id) values (pg_temp.u(101), pg_temp.u(604), pg_temp.u(610));
insert into public.sessions (id, workspace_id, service_id, practitioner_id, room_id, starts_at, ends_at, capacity, origin, state, offered_price_minor, currency)
select pg_temp.u(612 + n), pg_temp.u(101), pg_temp.u(610), pg_temp.u(604), pg_temp.u(611), pg_temp.at('15:00') + n * interval '1 day', pg_temp.at('16:00') + n * interval '1 day', 12, 'single', 'scheduled', 2000, 'EUR'
  from generate_series(0, 1) n;
select is(pg_temp.q(format('select public.book_session_once(%L, gen_random_uuid(), %L, %L)', pg_temp.u(101), pg_temp.u(612 + n), pg_temp.u(308))) ->> 'said', null, 'a class is booked for the one that will go: ' || n) from generate_series(0, 1) n;
update public.sessions s set starts_at = s.starts_at - interval '9 days', ends_at = s.ends_at - interval '9 days' where s.id in (pg_temp.u(612), pg_temp.u(613));
set local session_replication_role = replica;
insert into public.session_course_series (id, workspace_id, company_id, site_id, service_id, title, occurrences)
select pg_temp.u(614), m.workspace_id, m.company_id, m.site_id, pg_temp.u(610), 'Beginners', 5 from public.members m where m.id = pg_temp.u(201);
insert into public.session_enrolments (id, workspace_id, company_id, site_id, member_id, course_series_id, state, price_minor, currency, first_starts_at)
select pg_temp.u(615), m.workspace_id, m.company_id, m.site_id, pg_temp.u(308), pg_temp.u(614), 'active', 9000, 'EUR', now() - interval '30 days' from public.members m where m.id = pg_temp.u(201);
set local session_replication_role = origin;
select is(pg_temp.joins(309, 308), null, 'then the two are joined');
create function pg_temp.settle(n int, p_how text) returns text language sql as $$
  select coalesce(j ->> 'code', j #>> '{paid_by,kind}') from pg_temp.q(format('select public.session_place_settle_v1(%L, gen_random_uuid(), (select id from public.session_bookings where session_id = %L), %L)', pg_temp.u(101), pg_temp.u(612 + n), p_how)) j;
$$;
create function pg_temp.owed() returns text language sql as $$
  select string_agg(concat_ws(' ', right(i.member_id::text, 3), i.total_cents), ',' order by i.total_cents) from public.invoices i where i.member_id in (pg_temp.u(308), pg_temp.u(309));
$$;
select is(pg_temp.settle(0, 'invoice'), 'invoice', 'the class the joined record attended is charged');
select is(pg_temp.owed(), '309 2000', 'to the record that stays');
insert into public.session_entitlement_products (id, workspace_id, kind, name, sessions, validity_days, price_minor, currency)
values (pg_temp.u(616), pg_temp.u(101), 'session_pass', 'Ten classes', 10, 180, 12000, 'EUR');
insert into public.session_entitlements (workspace_id, member_id, product_id, product, sessions_left, valid_from, valid_until, state, source_kind, granted_by_member_id, grant_reason)
values (pg_temp.u(101), pg_temp.u(309), pg_temp.u(616), '{"kind": "session_pass", "name": "Ten classes", "sessions": 10, "category_ids": []}', 10, public.workspace_today(pg_temp.u(101)) - 30,
        public.workspace_today(pg_temp.u(101)) + 60, 'active', 'grant', pg_temp.u(201), 'gift');
update public.workspaces set feature_flags = feature_flags || '{"sessionPasses": true}' where id = pg_temp.u(101);
select is(pg_temp.settle(1, 'pass'), 'session_pass', 'the other one is paid by the pass of the record that stays');
select is(jsonb_typeof(pg_temp.q(format('select to_jsonb(public.session_enrolment_invoice(%L, gen_random_uuid(), %L))', pg_temp.u(101), pg_temp.u(615)))), 'string', 'and the course is invoiced');
select is(pg_temp.owed(), '309 2000,309 9000', 'to the record that stays as well');

select * from finish();
rollback;
