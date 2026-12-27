-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The invoice of a teacher takes the place of the bill the app wrote. An approved bill without a payment and without a credit is
-- withdrawn by the app on the day of the exchange, by a document that names the invoice; the invoice is owed once it is approved,
-- once, with its own tax. A bill that is paid or credited in part stays. Which of the two a supplier's statement makes is a choice
-- per supplier. Rolled back.
-- What a race would be: a payment while the invoice is linked. Both lock the payable before they read what is settled.
begin;
set local check_function_bodies = off;
select plan(56);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00013661' || lpad(n::text, 4, '0'))::uuid;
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
-- who captures what comes next: the admin, unless the test says otherwise
create function pg_temp.by() returns int language sql stable as $f$ select coalesce(nullif(current_setting('deskilo_test.by', true), ''), '2')::int $f$;
-- a bill of [p_supplier] captured by [by], [p_tax] of it input tax at 20 %; its id
create function pg_temp.bill(p_supplier int, p_ref text, p_gross int, p_tax int default null, p_more jsonb default '{}') returns text language sql as $f$
  select pg_temp.f(pg_temp.run_as(pg_temp.by(), format('select public.save_purchase_draft_v1(%L, %L, 0, %L)::text', pg_temp.u(101), gen_random_uuid(),
    jsonb_build_object('kind', 'bill', 'supplier_id', pg_temp.u(p_supplier), 'original_reference', p_ref, 'original_date', pg_temp.m(0),
      'payer_kind', 'unpaid', 'lines', jsonb_build_array(jsonb_build_object('description', 'Fees', 'gross_cents', p_gross)
        || case when p_tax is null then '{}'::jsonb else jsonb_build_object('net_cents', p_gross - p_tax, 'tax_cents', p_tax,
             'tax_rate_percent', 20, 'recoverable_tax_cents', p_tax) end)) || p_more)), 'purchase_id')
$f$;
create function pg_temp.submit(p_bill text) returns text language sql as $f$
  select pg_temp.f(pg_temp.run_as(pg_temp.by(), format('select public.submit_purchase_v1(%L, %L, 1, %L)::text', pg_temp.u(101), p_bill, gen_random_uuid())), 'state')
$f$;
-- decided by the one of the two who did not capture it
create function pg_temp.decide(p_bill text, p_yes boolean) returns text language sql as $f$
  select pg_temp.f(pg_temp.run_as((select case when d.submitter_member_id = pg_temp.u(202) then 1 else 2 end from public.purchase_documents d where d.id = p_bill::uuid), format('select public.decide_purchase_v1(%L, %L, 1, %L, ''said so'', %L)::text', pg_temp.u(101), p_bill, p_yes,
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
create temp table kept (k text primary key, v text) on commit drop;

-- the postings of the days [p_from] to [p_to], without the time they were computed at
create function pg_temp.books(p_from date, p_to date) returns jsonb language sql as $f$
  select (pg_temp.run_as(1, format('select public.compute_postings(%L, %L, %L, %L)::text', pg_temp.u(101), pg_temp.u(251), p_from, p_to))::jsonb) -> 'postings'
$f$;
-- the input tax of the return, over all days
create function pg_temp.vat_input() returns bigint language sql as $f$
  select coalesce(sum(t.deductible_cents), 0)::bigint from public.purchase_tax_lines(pg_temp.u(101)) t where t.reason is null
$f$;
-- the document that withdraws bill [p_bill]: how many, its day against today, its amount, and the invoice it names
create function pg_temp.withdrawal(p_bill text) returns text language sql as $f$
  select count(*) || ' ' || coalesce(bool_and(d.original_date = public.workspace_today(d.workspace_id)), false) || ' '
         || coalesce(sum((select sum(l.gross_cents) from public.purchase_lines l where l.purchase_id = d.id)), 0)
         || ' ' || coalesce(string_agg((select i.original_reference from public.purchase_documents i where i.id = d.gives_way_to), ','), '-')
    from public.purchase_documents d where d.original_document_id = p_bill::uuid and d.state = 'approved' and d.gives_way_to is not null
$f$;
-- credit notes of a supplier, and what suppliers owe: neither is there after an exchange
create function pg_temp.notes() returns text language sql as $f$
  select (select count(*) from public.purchase_documents d where d.kind = 'credit_note' and d.gives_way_to is null) || ' '
         || (select count(*) from public.purchase_supplier_credits)
$f$;
-- proposes, confirms and approves the statement of [p_supplier] for the month [p_month]; its bill
create function pg_temp.approved(p_req int, p_supplier int, p_month int) returns text language plpgsql as $f$
begin
  perform pg_temp.propose(1, p_req, p_supplier, p_month);
  perform pg_temp.confirm(1, p_req + 1, p_supplier, p_month);
  perform pg_temp.decide(pg_temp.doc(p_supplier, p_month), true);
  return pg_temp.doc(p_supplier, p_month);
end $f$;
-- the invoice [p_ref] of EUR 100 and EUR 20 of tax
create function pg_temp.taxed(p_supplier int, p_ref text) returns text language sql as $f$ select pg_temp.bill(p_supplier, p_ref, 12000, 2000) $f$;
-- the purchase figures of this month
create function pg_temp.kpi() returns text language sql as $f$
  select pg_temp.run_as(1, format('select public.kpi_vendor_quality(%L, %L, %L)::text', pg_temp.u(101), to_char(pg_temp.m(0), 'YYYY-MM'), to_char(pg_temp.m(0), 'YYYY-MM')))
$f$;
-- the documents the accounting source sends for the days [p_from] to [p_to]
create function pg_temp.source(p_from date, p_to date) returns jsonb language sql as $f$
  select (pg_temp.run_as(1, format('select public.accounting_source_snapshot_v1(%L, %L, %L)::text', pg_temp.u(101), p_from, p_to))::jsonb) -> 'purchases'
$f$;
create function pg_temp.k(p text) returns text language sql as $f$ select v from kept where k = p $f$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'fees1366-' || n || '@example.test', '', now(), now(), now()
  from generate_series(1, 3) n;
-- 1 the owner; 2 an admin who approves bills; 3 a member
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, role_permissions, feature_flags) values
  (pg_temp.u(101), 'Studio 1366', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
   '{"admin": ["managePurchases", "approveExpenses", "recordOutgoingPayments", "manageServices"], "member": []}',
   '{"services": true, "sessions": true, "moneyTab": true, "purchases": true, "sessionFreelanceFees": true, "purchaseAnalytics": true}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active'), (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, true, 'active'),
  (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, false, 'active');
insert into public.sites (id, workspace_id, name, legal_id, country_code, is_default) values
  (pg_temp.u(251), pg_temp.u(101), 'Studio', '73282932000074', 'FR', true);
-- 351 charges VAT, 352 does not
insert into public.suppliers (id, workspace_id, supplier_number, name, tax_id_entered, tax_identifier) values
  (pg_temp.u(351), pg_temp.u(101), '1', 'Emil Massage', 'FR83404833048', 'FR83404833048'), (pg_temp.u(352), pg_temp.u(101), '2', 'Noor Yoga', '', '');
insert into public.services (id, workspace_id, name, price_cents, duration_minutes, offered_as, usual_capacity, delivery) values
  (pg_temp.u(401), pg_temp.u(101), 'Massage', 6000, 60, 'class', 10, 'online');
insert into public.session_practitioners (id, workspace_id, display_name) values
  (pg_temp.u(301), pg_temp.u(101), 'Emil'), (pg_temp.u(302), pg_temp.u(101), 'Noor');
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id)
select pg_temp.u(101), pg_temp.u(p), pg_temp.u(401) from generate_series(301, 302) p;
insert into public.session_practitioner_engagements (id, workspace_id, practitioner_id, kind, valid_from) values
  (pg_temp.u(501), pg_temp.u(101), pg_temp.u(301), 'contractor', pg_temp.m(8)), (pg_temp.u(502), pg_temp.u(101), pg_temp.u(302), 'contractor', pg_temp.m(8));
insert into public.session_practitioner_engagement_suppliers (engagement_id, workspace_id, supplier_id) values
  (pg_temp.u(501), pg_temp.u(101), pg_temp.u(351)), (pg_temp.u(502), pg_temp.u(101), pg_temp.u(352));
create function pg_temp.r(p_engagement int, p_more jsonb default '{}') returns jsonb language sql as $f$
  select jsonb_build_object('engagement_id', pg_temp.u(p_engagement), 'basis', 'session', 'amount_minor', 10000, 'valid_from', pg_temp.m(8)) || p_more
$f$;
do $do$ begin
  perform pg_temp.rule(1, 1001, pg_temp.r(501));
  perform pg_temp.rule(1, 1002, pg_temp.r(502));
  perform pg_temp.session(600 + n, 301, 401, pg_temp.m(n) + 3, '10:00') from generate_series(1, 8) n;
  perform pg_temp.session(620 + n, 302, 401, pg_temp.m(n) + 3, '10:00') from generate_series(1, 8) n;
end $do$;

-- ── EUR 100 confirmed and approved, then an invoice of EUR 100 plus EUR 20 ──────────────────────────────────────────
insert into kept values ('g1', pg_temp.approved(1100, 351, 8)), ('i1', pg_temp.taxed(351, 'E-1'));
select is(pg_temp.owed(pg_temp.k('g1')), '1 10000', 'the bill the app wrote is owed');
insert into kept values ('ask', pg_temp.link(1, 1110, 351, 8, pg_temp.k('i1')));
select is(pg_temp.f(pg_temp.k('ask'), 'answer') || ' ' || pg_temp.f(pg_temp.k('ask'), 'difference_minor'), 'difference 2000', 'an invoice of another amount asks about the difference');
select is(pg_temp.withdrawal(pg_temp.k('g1')) || ' ' || pg_temp.owed(pg_temp.k('g1')), '0 false 0 - 1 10000', 'and until it is accepted nothing changed');
insert into kept values ('l1', pg_temp.link(1, 1111, 351, 8, pg_temp.k('i1'), 2000));
select is(pg_temp.f(pg_temp.k('l1'), 'statement.document.reference') || ' ' || pg_temp.f(pg_temp.k('l1'), 'statement.document.origin')
          || ' ' || pg_temp.f(pg_temp.k('l1'), 'statement.document.state'), 'E-1 invoice draft', 'the invoice is the document of the statement');
select is(pg_temp.withdrawal(pg_temp.k('g1')), '1 true 10000 E-1', 'the bill is withdrawn once, today, and says for which invoice');
select is(pg_temp.owed(pg_temp.k('g1')), '1 0', 'and is not owed any more');
select is(pg_temp.bill_state(pg_temp.k('g1')), 'approved', 'the bill itself stays as it was approved');
select is(pg_temp.link(1, 1111, 351, 8, pg_temp.k('i1'), 2000), pg_temp.k('l1'), 'the same request gives the same answer');
select is(pg_temp.f(pg_temp.link(1, 1112, 351, 8, pg_temp.k('i1')), 'answer') || ' ' || pg_temp.withdrawal(pg_temp.k('g1')), 'done 1 true 10000 E-1', 'and another request withdraws nothing twice');
select is(pg_temp.submit(pg_temp.k('i1')), 'pending', 'the invoice takes the normal approval');
select ok(pg_temp.run_as(1, format('select public.purchase_approval_page_v1(%L)::text', pg_temp.u(101))) like '%' || pg_temp.k('i1') || '%', 'it stands with the purchases that wait for a decision');
select is(pg_temp.decide(pg_temp.k('i1'), true) || ' ' || pg_temp.owed(pg_temp.k('i1')), 'approved 1 12000', 'approved, it is owed: EUR 120, once');
select is((select sum((public.purchase_obligation_json(o) ->> 'remaining_cents')::bigint) from public.purchase_obligations o)::bigint, 12000::bigint, 'and nothing else is');
select is(pg_temp.vat_input(), 2000::bigint, 'EUR 20 are input tax');
select is(pg_temp.notes(), '0 0', 'without a credit note of the teacher and without anything the supplier owes');
select is(pg_temp.f(pg_temp.kpi(), 'spend.documents') || ' ' || pg_temp.f(pg_temp.kpi(), 'spend.credit_notes') || ' ' || pg_temp.f(pg_temp.kpi(), 'spend.cost_minor'), '2 0 10000',
          'the figures count the cost once and no credit note');
select is((select count(*) from jsonb_array_elements(pg_temp.books(pg_temp.m(0), pg_temp.m(0) + 40)) p where p ->> 'document_id' in (pg_temp.k('g1'), pg_temp.k('i1'))
             or p ->> 'document_id' = (select id::text from public.purchase_documents where gives_way_to is not null)), 3::bigint, 'the books show the bill, its withdrawal and the invoice');
select is((select string_agg(p ->> 'kind', ',' order by p ->> 'kind') from jsonb_array_elements(pg_temp.books(pg_temp.m(0), pg_temp.m(0) + 40)) p), 'supplier_bill,supplier_bill,supplier_bill_withdrawn',
          'and none of them calls it a credit note');
insert into kept values ('d1', pg_temp.run_as(1, format('select public.purchase_detail_v1(%L, %L)::text', pg_temp.u(101), pg_temp.k('g1'))));
select is(pg_temp.f(pg_temp.k('d1'), 'withdrawal.invoice_reference') || ' ' || pg_temp.f(pg_temp.k('d1'), 'credit_notes'), 'E-1 []', 'the page of the bill names the invoice and lists no credit note');
select is(pg_temp.f(pg_temp.run_as(2, format('select public.qualify_purchase_tax_v1(%L, %L, %L, ''[{"line_no": 1}]'')::text', pg_temp.u(101), gen_random_uuid(), pg_temp.k('g1'))), 'x'), 'DKD01',
          'its tax is not stated any more');
select throws_ok(format('update public.purchase_documents set category = ''x'' where id = %L', pg_temp.k('g1')), 'DKD01', null, 'an approved bill stays frozen');
select is((select string_agg(p ->> 'kind' || ' ' || coalesce(p #>> '{withdrawal,invoice_reference}', '-') || ' ' || coalesce((p #>> '{withdrawal,id}' = p ->> 'id')::text, '-')
             || ' ' || coalesce((p #>> '{withdrawal,bill_id}' = p ->> 'id')::text, '-'), ',' order by p ->> 'kind', p ->> 'original_reference') from jsonb_array_elements(pg_temp.source(pg_temp.m(0), pg_temp.m(0) + 40)) p),
          'bill E-1 false true,bill - - -,credit_note E-1 true false', 'the source of an export marks the withdrawal and the bill, and nothing else');

-- ── an invoice that is approved already ─────────────────────────────────────────────────────────────────────────────
insert into kept values ('g2', pg_temp.approved(1200, 351, 7)), ('i2', pg_temp.taxed(351, 'E-2'));
do $do$ begin perform pg_temp.submit(pg_temp.k('i2')); perform pg_temp.decide(pg_temp.k('i2'), true); end $do$;
select is(pg_temp.owed(pg_temp.k('g2')) || ' ' || pg_temp.owed(pg_temp.k('i2')), '1 10000 1 12000', 'both are approved: owed twice');
select is(pg_temp.f(pg_temp.link(1, 1210, 351, 7, pg_temp.k('i2'), 2000), 'answer') || ' ' || pg_temp.owed(pg_temp.k('g2')) || ' ' || pg_temp.owed(pg_temp.k('i2')),
          'done 1 0 1 12000', 'linked, the bill gives way and the invoice is owed once');

-- ── a bill that is paid or credited in part ─────────────────────────────────────────────────────────────────────────
insert into kept values ('g3', pg_temp.approved(1300, 351, 6)), ('i3', pg_temp.taxed(351, 'E-3'));
select is(pg_temp.f(pg_temp.run_as(2, format('select public.record_supplier_payment_v1(%L, %L, 4000, %s, %L, %L, ''bank_transfer'', ''wire'')::text', pg_temp.u(101), o.id, o.revision,
            gen_random_uuid(), pg_temp.m(0))), 'obligation.remaining_cents'), '6000', 'a part is paid') from public.purchase_obligations o where o.purchase_id = pg_temp.k('g3')::uuid;
select is(pg_temp.f(pg_temp.link(1, 1310, 351, 6, pg_temp.k('i3'), 2000), 'x'), 'DKO18 approved_without_tax', 'the bill stays, and the invoice is refused as before');
select is(pg_temp.withdrawal(pg_temp.k('g3')) || ' ' || pg_temp.owed(pg_temp.k('g3')) || ' ' || pg_temp.bill_state(pg_temp.k('i3')), '0 false 0 - 1 6000 draft', 'with nothing changed on either');
insert into kept values ('g4', pg_temp.approved(1400, 351, 5)), ('i4', pg_temp.taxed(351, 'E-4'));
insert into kept values ('cn', pg_temp.bill(351, 'E-4C', 1500, null, jsonb_build_object('kind', 'credit_note', 'original_document_id', pg_temp.k('g4'))));
select is(pg_temp.f(pg_temp.run_as(1, format('select public.apply_supplier_credit_note_v1(%L, %L, 1, %L)::text', pg_temp.u(101), pg_temp.k('cn'), gen_random_uuid())), 'state'), 'approved', 'a part is credited');
select is(pg_temp.f(pg_temp.link(1, 1410, 351, 5, pg_temp.k('i4'), 2000), 'x') || ' ' || pg_temp.withdrawal(pg_temp.k('g4')) || ' ' || pg_temp.owed(pg_temp.k('g4')),
          'DKO18 approved_without_tax 0 false 0 - 1 8500', 'the same holds for a credited bill');
select is(pg_temp.link(3, 1411, 351, 5, pg_temp.k('i4'), 2000), 'ERR DKN01', 'a member links nothing');

-- ── a bill of a month that was exported ─────────────────────────────────────────────────────────────────────────────
insert into kept values ('g5', pg_temp.approved(1500, 351, 4)), ('i5', pg_temp.taxed(351, 'E-5'));
alter table public.purchase_documents disable trigger user;
update public.purchase_documents set original_date = pg_temp.m(1) + 4, received_on = pg_temp.m(1) + 4 where id = pg_temp.k('g5')::uuid;
alter table public.purchase_documents enable trigger user;
insert into kept values ('month', pg_temp.books(pg_temp.m(1), pg_temp.m(0) - 1)::text);
insert into kept values ('source', pg_temp.source(pg_temp.m(1), pg_temp.m(0) - 1)::text);
select ok(pg_temp.k('month') like '%' || pg_temp.k('g5') || '%', 'the bill is in the books of the last month');
select is((select string_agg(k, ',' order by k) from jsonb_object_keys(pg_temp.k('source')::jsonb -> 0) k),
          'booked_on,category,currency,due_on,id,kind,lines,original_date,original_document_id,original_reference,payer_kind,payer_member_id,received_on,supplier_id',
          'and in the source of its export, with the keys it had before');
select is(pg_temp.f(pg_temp.link(1, 1510, 351, 4, pg_temp.k('i5'), 2000), 'answer') || ' ' || pg_temp.withdrawal(pg_temp.k('g5')), 'done 1 true 10000 E-5', 'it gives way today');
select is(pg_temp.books(pg_temp.m(1), pg_temp.m(0) - 1)::text, pg_temp.k('month'), 'and the books of that month are the same');
select is(pg_temp.source(pg_temp.m(1), pg_temp.m(0) - 1)::text, pg_temp.k('source'), 'and so is what an export of that month is made from');
select is((select p #>> '{withdrawal,invoice_reference}' from jsonb_array_elements(pg_temp.source(pg_temp.m(1), pg_temp.m(0) + 40)) p where p ->> 'id' = pg_temp.k('g5')), 'E-5',
          'a source that holds both days marks the bill');

-- ── an invoice that is rejected afterwards ──────────────────────────────────────────────────────────────────────────
insert into kept values ('g6', pg_temp.approved(1600, 351, 3)), ('i6', pg_temp.bill(351, 'E-6', 10000));
select is(pg_temp.f(pg_temp.link(1, 1610, 351, 3, pg_temp.k('i6')), 'statement.document.origin') || ' ' || pg_temp.withdrawal(pg_temp.k('g6')), 'invoice 1 true 10000 E-6',
          'an invoice of the same amount without tax takes the place as well');
select is(pg_temp.submit(pg_temp.k('i6')) || ' ' || pg_temp.decide(pg_temp.k('i6'), false), 'pending rejected', 'it is rejected');
select is(pg_temp.f(pg_temp.run_as(1, format('select public.session_fee_statements_v1(%L)::text', pg_temp.u(101))), 'x') is not null
          and public.session_fee_statement_json(pg_temp.st(351, 3)) #>> '{document,state}' = 'rejected', true, 'the statement says so: it has no bill');
insert into kept values ('i7', pg_temp.bill(351, 'E-7', 10000));
select is(pg_temp.f(pg_temp.link(1, 1611, 351, 3, pg_temp.k('i7')), 'statement.document.reference') || ' ' || pg_temp.withdrawal(pg_temp.k('g6')), 'E-7 1 true 10000 E-6', 'another invoice takes its place');
do $do$ begin perform pg_temp.submit(pg_temp.k('i7')); perform pg_temp.decide(pg_temp.k('i7'), false); end $do$;
select is(pg_temp.f(pg_temp.confirm(1, 1612, 351, 3, ', false, null, true'), 'statement.document.origin') || ' ' || (pg_temp.doc(351, 3) not in (pg_temp.k('g6'), pg_temp.k('i7')))
          || ' ' || pg_temp.bill_state(pg_temp.doc(351, 3)), 'generated true pending', 'or the bill is written again');

-- ── who may withdraw the approved bill ──────────────────────────────────────────────────────────────────────────────
-- what the admins may do from here on
create function pg_temp.admins(p_more jsonb) returns void language sql as $f$
  update public.workspaces set role_permissions = jsonb_build_object('admin', '["managePurchases", "viewFinances"]'::jsonb || p_more, 'member', '[]'::jsonb)
   where id = pg_temp.u(101)
$f$;
insert into kept values ('g8', pg_temp.approved(1800, 351, 2)), ('i8', pg_temp.taxed(351, 'E-8'));
insert into kept values ('r8', (pg_temp.st(351, 2)).revision::text);
do $do$ begin perform pg_temp.admins('[]'); end $do$;
select is(pg_temp.f(pg_temp.link(2, 1810, 351, 2, pg_temp.k('i8'), 2000), 'x'), 'DKO18 withdrawal_right', 'without the right to approve expenses nobody withdraws an approved bill');
select is(pg_temp.owed(pg_temp.k('g8')) || ' ' || pg_temp.withdrawal(pg_temp.k('g8')) || ' ' || (pg_temp.doc(351, 2) = pg_temp.k('g8')) || ' '
          || coalesce((pg_temp.st(351, 2)).invoice_id::text, '-') || ' ' || ((pg_temp.st(351, 2)).revision::text = pg_temp.k('r8')),
          '1 10000 0 false 0 - true - true', 'the bill is still owed and the statement is as it was');
do $do$ begin perform pg_temp.admins('["approveExpenses"]'); end $do$;
select is(pg_temp.f(pg_temp.link(2, 1811, 351, 2, pg_temp.k('i8'), 2000), 'x') || ' ' || pg_temp.owed(pg_temp.k('g8')), 'DKX11 1 10000',
          'who captured the invoice leaves it to the other person who may decide');
do $do$ begin perform set_config('deskilo_test.by', '1', true); end $do$;
insert into kept values ('i10', pg_temp.taxed(351, 'E-10'));
do $do$ begin perform set_config('deskilo_test.by', '2', true); perform pg_temp.submit(pg_temp.k('i10')); end $do$;
select is((select d.state || ' ' || (d.submitter_member_id = pg_temp.u(201)) || ' ' || (d.submitted_by_member_id = pg_temp.u(202))
            from public.purchase_documents d where d.id = pg_temp.k('i10')::uuid), 'pending true true', 'one person captures an invoice and the other one submits it');
select is(pg_temp.f(pg_temp.link(2, 1813, 351, 2, pg_temp.k('i10'), 2000), 'x') || ' ' || pg_temp.owed(pg_temp.k('g8')) || ' ' || pg_temp.withdrawal(pg_temp.k('g8')),
          'DKX11 1 10000 0 false 0 -', 'who submitted it leaves it to the other person as well');
do $do$ begin perform pg_temp.admins('[]'); perform set_config('deskilo_test.by', '1', true); end $do$;
insert into kept values ('i9', pg_temp.taxed(351, 'E-9'));
select is((select count(*) from public.events e where e.type = 'sole_decision' and e.payload ->> 'what' = 'bill_withdrawn'), 0::bigint, 'nobody decided alone so far');
select is(pg_temp.f(pg_temp.link(1, 1812, 351, 2, pg_temp.k('i9'), 2000), 'answer') || ' ' || pg_temp.withdrawal(pg_temp.k('g8')), 'done 1 true 10000 E-9', 'the only person who decides links their own');
select is((select string_agg(concat_ws(' ', e.payload ->> 'amount_cents', e.payload ->> 'reference'), ',') from public.events e
            where e.type = 'sole_decision' and e.payload ->> 'what' = 'bill_withdrawn'), '10000 E-9', 'and that is recorded');
do $do$ begin perform pg_temp.admins('["approveExpenses", "recordOutgoingPayments", "manageServices"]'); perform set_config('deskilo_test.by', '', true); end $do$;

-- ── the choice of a supplier ────────────────────────────────────────────────────────────────────────────────────────
select is(public.session_fee_statement_json(pg_temp.st(351, 3)) ->> 'on_confirm', 'generate', 'without a choice the setting of the business holds');
select is(pg_temp.f(pg_temp.rule(1, 1701, pg_temp.r(502, jsonb_build_object('valid_from', pg_temp.m(12), 'valid_until', pg_temp.m(8), 'fee_on_confirm', 'later'))), 'x'), 'DKO18 on_confirm', 'a choice is one of the two');
select is(pg_temp.rule(3, 1702, pg_temp.r(502, '{"fee_on_confirm": "await"}')), 'ERR DKN01', 'and needs the right to the fees');
do $do$ begin perform pg_temp.rule(1, 1703, pg_temp.r(502, jsonb_build_object('valid_from', pg_temp.m(12), 'valid_until', pg_temp.m(8), 'fee_on_confirm', 'await'))); end $do$;
select is((select string_agg(coalesce(s.fee_on_confirm, '-'), ',' order by s.id) from public.suppliers s where s.workspace_id = pg_temp.u(101)), '-,await', 'it is kept on the supplier of the engagement alone');
do $do$ begin perform pg_temp.propose(1, 1710, 352, 8); end $do$;
select is(coalesce(pg_temp.f(pg_temp.confirm(1, 1711, 352, 8), 'statement.document'), 'none') || ' ' || (pg_temp.st(352, 8)).state, 'none confirmed', 'a statement of this supplier then makes no bill');
do $do$ begin perform pg_temp.rule(1, 1704, pg_temp.r(502, jsonb_build_object('valid_from', pg_temp.m(16), 'valid_until', pg_temp.m(12), 'fee_on_confirm', 'generate')));
  insert into public.setting_values (scope, workspace_id, key, value) values ('workspace', pg_temp.u(101), 'sessions.fee_on_confirm', '"await"');
  perform pg_temp.propose(1, 1720, 352, 7); end $do$;
select is(pg_temp.f(pg_temp.confirm(1, 1721, 352, 7), 'statement.document.origin'), 'generated', 'changed back, it writes one, whatever the business awaits');
do $do$ begin perform pg_temp.rule(1, 1705, pg_temp.r(502, jsonb_build_object('valid_from', pg_temp.m(20), 'valid_until', pg_temp.m(16)))); end $do$;
select is((select s.fee_on_confirm from public.suppliers s where s.id = pg_temp.u(352)), 'generate', 'a rule that does not name the choice leaves it');

select * from finish();
rollback;
