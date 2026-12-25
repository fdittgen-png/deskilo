-- SPDX-License-Identifier: AGPL-3.0-or-later
-- What the classes earned, read again later and beside other figures: a past period keeps its answer, money paid back is
-- taken off what was received, passes sold three in a line at the counter, and an item's margin.
--
-- Worked out by hand.
--   A pass of three at 100.00: 33.33 for the first class, over; 66.67 are not used. Later 33.33 and 33.34 for two classes to
--   come, the first given back, 60.00 credited: 33.33 out of what is left, 26.67 from the newest, 20.00 of it paid back.
--   Three passes at 1.11 net and 20 %: 4.00 in one line, 1.33, 1.33 and 1.34.
--   Places at 25.00 and 20.00 gathered in one invoice of 45.00, 30.00 of it paid: 16.67 and 13.33.
begin;
select plan(43);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00009961' || lpad(n::text, 4, '0'))::uuid $$;
-- [p_sql] as person [n]: its answer, or the refusal's code with its detail
create function pg_temp.run_as(n int, p_sql text) returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')::text, true);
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
create function pg_temp.f(p text, k text) returns text language sql immutable as $f$
  select case when p like '{%' then p::jsonb ->> k else p end $f$;
-- a command with the business and a request id before what it is asked
-- a command with the business and a request id before what it is asked
create function pg_temp.ask(n int, p_command text, p_req int, variadic p_with text[]) returns text language sql as $f$
  select pg_temp.run_as(n, format('select public.%I(%L, %L, %s)::text', p_command, pg_temp.u(101), pg_temp.u(p_req),
    (select string_agg(coalesce(quote_literal(x), 'null'), ', ' order by o) from unnest(p_with) with ordinality w(x, o)))) $f$;
-- the live place of person [n] in a class, and the place as it was before it was moved or cancelled
-- the live place of person [n] in a class
create function pg_temp.at(p_session uuid, n int) returns uuid language sql stable as $f$
  select id from public.session_bookings where session_id = p_session and member_id = pg_temp.u(200 + n)
   order by (state <> 'cancelled') desc, created_datetime desc limit 1 $f$;
create function pg_temp.put(k text, v text) returns void language sql as $f$ select set_config('t.' || k, coalesce(v, ''), false) $f$;
create function pg_temp.got(k text) returns uuid language sql stable as $f$ select nullif(current_setting('t.' || k, true), '')::uuid $f$;
-- the shares of an invoice: each with its kind and amount, in the order they were written
-- the amounts from [p_from] to [p_to] days from now, without the moment they were worked out
create function pg_temp.amounts(p_from int, p_to int, p_cut text default null) returns jsonb language sql as $f$
  select pg_temp.run_as(1, format('select (public.kpi_session_sales(%L, %L, %L, %L) - ''computed_at'')::text', pg_temp.u(101),
    date_trunc('day', now()) + make_interval(days => p_from), date_trunc('day', now()) + make_interval(days => p_to), p_cut))::jsonb $f$;
-- one amount of today
create function pg_temp.today(k text) returns bigint language sql as $f$ select coalesce((pg_temp.amounts(0, 1) #>> array['currencies', '0', k])::bigint, 0) $f$;
-- the amounts, their parts by service and by teacher without today's names, and the rows of a period that is over
create function pg_temp.past() returns text language sql as $f$ select pg_temp.amounts(-45, -30)::text || (select string_agg((p.x - 'name')::text, '' order by c.cut, p.x ->> 'key')
    from unnest(array['service', 'practitioner']) c(cut) cross join lateral jsonb_array_elements(pg_temp.amounts(-45, -30, c.cut) #> '{currencies,0,parts}') p(x)) || pg_temp.run_as(1, format(
  'select string_agg(public.kpi_session_sale_rows_v1(%L, %L, %L, m)::text, '''' order by m) from unnest(array[''invoiced'', ''received'']) m', pg_temp.u(101),
  date_trunc('day', now()) - interval '45 days', date_trunc('day', now()) - interval '30 days')) $f$;
create function pg_temp.worth(p_n int, p_class int) returns bigint language sql stable as $f$
  select coalesce(sum(a.amount_minor), 0)::bigint from public.session_sale_allocations a join public.session_bookings b on b.id = a.booking_id
   where b.member_id = pg_temp.u(200 + p_n) and a.session_id = pg_temp.u(p_class) $f$;
grant execute on all functions in schema pg_temp to authenticated;

-- 1 the owner; 2 to 4 customers; 5 the owner of another business
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'money996-' || n || '@example.test', '', now(), now(), now()
  from generate_series(1, 5) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address, default_locale)
select pg_temp.u(n), 'Studio ' || n, 'FR', 'EUR', 'UTC', pg_temp.u(case n when 101 then 1 else 5 end),
   '{"workspaceOverview": true, "workspaceStatus": true, "invoicing": true, "standaloneInvoicing": true, "invoiceCreditNotes": true, "services": true, "sessions": true, "sessionPasses": true, "purchaseAnalytics": true, "purchases": true, "counterReceipts": true, "counterTillSessions": true, "counterIscaFr": true}',
   '{"member": ["makeReservations"]}', 'vat_registered', 'FR40303265045', '30326504500014', '4 avenue de Castelnau', 'Pézenas', '34120',
   '4 avenue de Castelnau, 34120 Pézenas', 'fr' from unnest(array[101, 102]) n;
update public.workspaces set vat_regime_confirmed_at = now() where id in (pg_temp.u(101), pg_temp.u(102));
delete from public.validation_policies where workspace_id = pg_temp.u(101);
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
select pg_temp.u(200 + n), pg_temp.u(case n when 5 then 102 else 101 end), pg_temp.u(n), n in (1, 5), n in (1, 5), 'active', '2026-01-01' from generate_series(1, 5) n;
update public.profiles set display_name = 'Person ' || right(id::text, 1), street = '1 rue X', postal_code = '75001', city = 'Paris', country_code = 'FR'
 where id in (select pg_temp.u(n) from generate_series(1, 5) n);
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, active, valid_from) values
  (pg_temp.u(601), pg_temp.u(101), 'Normal 20 %', 20, 'S', true, true, '2000-01-01') on conflict do nothing;
insert into public.services (id, workspace_id, name, price_cents, vat_rate_id, duration_minutes, offered_as, usual_capacity, delivery, session_opens_days) values
  (pg_temp.u(301), pg_temp.u(101), 'Vinyasa', 2000, pg_temp.u(601), 60, 'class', 12, 'on_site', 60);
insert into public.services (id, workspace_id, name, price_cents, vat_rate_id, active) values (pg_temp.u(311), pg_temp.u(101), 'Two classes', 111, pg_temp.u(601), true);
insert into public.session_practitioners (id, workspace_id, display_name) values (pg_temp.u(501), pg_temp.u(101), 'Ana'), (pg_temp.u(502), pg_temp.u(101), 'Ben');
insert into public.session_rooms (id, workspace_id, name, kind, capacity) values (pg_temp.u(401), pg_temp.u(101), 'Studio 1', 'yoga', 12);
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id) values (pg_temp.u(101), pg_temp.u(501), pg_temp.u(301)), (pg_temp.u(101), pg_temp.u(502), pg_temp.u(301));
insert into public.session_entitlement_products (id, workspace_id, kind, name, sessions, validity_days, category_ids, price_minor, currency, catalogue_item_id) values
  (pg_temp.u(901), pg_temp.u(101), 'session_pass', 'Three classes', 3, 180, '{}', 10000, 'EUR', null),
  (pg_temp.u(902), pg_temp.u(101), 'session_pass', 'Two classes', 2, 180, '{}', 111, 'EUR', pg_temp.u(311));
insert into public.sessions (id, workspace_id, service_id, practitioner_id, room_id, starts_at, ends_at, capacity, origin, state, offered_price_minor, currency)
select pg_temp.u(700 + n), pg_temp.u(101), pg_temp.u(301), pg_temp.u(501), pg_temp.u(401), d.at, d.at + interval '1 hour', 12, 'single', 'scheduled', 2000, 'EUR'
  from generate_series(1, 6) n cross join lateral (select date_trunc('hour', now()) + make_interval(days => 3 + n) as at) d;

-- ── a period that is over ──
do $$ declare v text; begin
  v := pg_temp.ask(1, 'session_entitlement_sell_v1', 1001, pg_temp.u(202)::text, pg_temp.u(901)::text, 'settled', null);
  perform pg_temp.put('sale', pg_temp.f(v, 'invoice_id'));
  insert into public.invoice_matches (workspace_id, invoice_id, paid_cents, resolution, status) values (pg_temp.u(101), pg_temp.got('sale'), 10000, 'exact', 'confirmed');
  v := pg_temp.ask(2, 'book_session_once', 1002, pg_temp.u(701)::text, pg_temp.u(202)::text);
  v := pg_temp.ask(2, 'book_session_once', 1003, pg_temp.u(702)::text, pg_temp.u(202)::text);
end $$;
-- all that was forty days ago, and the first of the two classes is over
set local session_replication_role = replica;
update public.invoices set issued_at = now() - interval '41 days' where id = pg_temp.got('sale');
update public.sessions set starts_at = now() - interval '40 days', ends_at = now() - interval '40 days' + interval '1 hour',
       occupied = tstzrange(now() - interval '40 days', now() - interval '40 days' + interval '1 hour'), state = 'completed' where id = pg_temp.u(701);
update public.session_bookings set state = 'attended', checked_in_at = now() - interval '40 days', checked_in_via = 'roster' where id = pg_temp.at(pg_temp.u(701), 2);
update public.session_sale_allocations set written_at = now() - interval '41 days', day = (now() - interval '40 days')::date where session_id = pg_temp.u(701);
insert into public.invoice_match_payments (workspace_id, company_id, invoice_id, payment_ledger_id, amount_cents, resolution, matched_at)
select i.workspace_id, i.company_id, i.id, gen_random_uuid(), 10000, 'exact', now() - interval '39 days' from public.invoices i where i.id = pg_temp.got('sale');
set local session_replication_role = origin;
select is((pg_temp.amounts(-45, -30) #> '{currencies,0}') - 'parts',
          '{"currency": "EUR", "invoiced_minor": 10000, "received_minor": 10000, "value_minor": 3333, "not_used_minor": 6667, "not_allocated_minor": 0}'::jsonb,
          'a pass of three sold, one class over: 66.67 are not used, although a second class is booked');
do $$ begin perform set_config('t.before', pg_temp.past(), false); end $$;
do $$ begin perform pg_temp.ask(2, 'book_session_once', 1004, pg_temp.u(703)::text, pg_temp.u(202)::text); end $$;
select is(pg_temp.worth(2, 703), 3334::bigint, 'the last class takes all that is left');
select is(pg_temp.past(), current_setting('t.before'), 'the past period is the same after a later use');
update public.services set price_cents = 2500, name = 'Vinyasa flow' where id = pg_temp.u(301);
update public.session_entitlement_products set price_minor = 12000, name = 'Three' where id = pg_temp.u(901);
select is(pg_temp.past(), current_setting('t.before'), 'after a price and a name');
update public.sessions set practitioner_id = pg_temp.u(502) where id = pg_temp.u(702);
update public.session_practitioners set display_name = 'Anna' where id = pg_temp.u(501);
select is(pg_temp.past(), current_setting('t.before'), 'after another teacher, and the first one under a new name');
select is(pg_temp.f(pg_temp.ask(1, 'session_entitlement_give_back_v1', 1005, (select b.paid_ref::text from public.session_bookings b where b.id = pg_temp.at(pg_temp.u(701), 2)), 'the class was cut short'), 'sessions_left'),
          '1', 'the class that is over is given back');
select is(pg_temp.past(), current_setting('t.before'), 'after a use given back');
select is(pg_temp.today('value_minor'), -3333::bigint, 'which is a counter-row of today');
do $$ begin perform pg_temp.put('note', pg_temp.f(pg_temp.run_as(1, format('select public.issue_invoice_credit_note_v1(%L, %L, %L, %L::jsonb)::text', pg_temp.u(101), pg_temp.got('sale'), pg_temp.u(1006),
  jsonb_build_array(jsonb_build_object('line_id', (select i.lines #>> '{0,commercial,line_id}' from public.invoices i where i.id = pg_temp.got('sale')), 'quantity', '0.6')))), 'invoice_id')); end $$;
select is(pg_temp.past(), current_setting('t.before'), 'after a refund');
select is(pg_temp.worth(2, 701) || ' ' || pg_temp.worth(2, 702) || ' ' || pg_temp.worth(2, 703), '0 3333 667', '60.00 credited: what is left first, then the newest');
select is(pg_temp.today('invoiced_minor') || ' ' || pg_temp.today('received_minor'), '-6000 0', 'credited today, and nothing paid back yet');
do $$ begin perform pg_temp.run_as(1, format('select public.settle_credit_invoice(%L, '''', 2000, null, ''transfer'')::text', pg_temp.got('note'))); end $$;
select is(pg_temp.today('received_minor'), -2000::bigint, 'money paid back is taken off what was received');
do $$ begin perform pg_temp.run_as(1, format('select public.settle_credit_invoice(%L, '''', 1000, null, ''credit'')::text', pg_temp.got('note'))); end $$;
select is(pg_temp.today('received_minor'), -2000::bigint, 'what is kept for the next invoice is not');
select is(pg_temp.past(), current_setting('t.before'), 'and the past period is still the same');

-- ── the counter: three passes in one line ──
do $$ declare v text; begin
  perform pg_temp.put('till', pg_temp.f(pg_temp.ask(1, 'counter_till_save_v1', 1100, null, 'Till', null, 'true'), 'till_id'));
  v := pg_temp.ask(1, 'counter_session_open_v1', 1101, pg_temp.got('till')::text, '10000', null);
  perform pg_temp.put('receipt', pg_temp.f(pg_temp.run_as(1, format('select public.counter_receipt_draft_v1(%L, %L, null, null, %L::jsonb)::text', pg_temp.u(101), pg_temp.u(1102),
    jsonb_build_object('source_ref', 'three', 'till_id', pg_temp.got('till'), 'financial_subject_id', pg_temp.u(203), 'price_basis', 'net',
      'lines', jsonb_build_array(jsonb_build_object('item_id', pg_temp.u(311), 'quantity', '3', 'unit_price', '1.11'))))), 'receipt_id'));
  v := pg_temp.run_as(1, format('select public.counter_receipt_finalize_v1(%L, %L, %L, 1, ''[{"kind": "cash", "amount_minor": 400}]''::jsonb)::text', pg_temp.u(101), pg_temp.u(1103), pg_temp.got('receipt')));
end $$;
create function pg_temp.counter() returns text language sql as $f$
  select string_agg(s.line_minor || ' ' || s.credited_minor || ' ' || s.allocated_minor || ' ' || s.left_minor, ', ' order by s.line_minor, s.allocated_minor desc)
    from public.session_entitlements e cross join lateral public.session_sale_state(e.workspace_id, e.id, null) s where e.workspace_id = pg_temp.u(101) and e.source_kind = 'counter' $f$;
select is((select string_agg(s.line_minor::text, ' ' order by e.source_unit) from public.session_entitlements e cross join lateral public.session_sale_state(e.workspace_id, e.id, null) s
            where e.workspace_id = pg_temp.u(101) and e.source_kind = 'counter'), '133 133 134', 'three passes for 4.00: the last takes the rest of the division');
select is(pg_temp.today('invoiced_minor') || ' ' || pg_temp.today('received_minor'), '-5600 -1600', 'sold and paid at the counter today');
do $$ begin
  perform pg_temp.ask(3, 'book_session_once', 1110, pg_temp.u(704)::text, pg_temp.u(203)::text);
  perform pg_temp.ask(3, 'book_session_once', 1111, pg_temp.u(705)::text, pg_temp.u(203)::text);
end $$;
select is((select count(distinct a.entitlement_id) || ' ' || (sum(a.amount_minor) = max(s.line_minor)) from public.session_sale_allocations a
             cross join lateral public.session_sale_state(a.workspace_id, a.entitlement_id, null) s where a.session_id in (pg_temp.u(704), pg_temp.u(705))), '1 true',
          'two classes take one of them whole');
create function pg_temp.correct(p_req int, p_qty text) returns text language sql as $f$
  select pg_temp.run_as(1, format('select ((public.counter_receipt_correct_v1(%L, %L, %L, %L::jsonb)) #>> ''{totals,gross_minor}'')', pg_temp.u(101), pg_temp.u(p_req), pg_temp.got('receipt'),
    jsonb_build_object('reason', 'returned', 'lines', jsonb_build_array(jsonb_build_object('corrects_line_id', (select l.id from public.counter_receipt_lines l where l.receipt_id = pg_temp.got('receipt')), 'quantity', p_qty))))) $f$;
grant execute on all functions in schema pg_temp to authenticated;
select is(pg_temp.correct(1120, '1'), '133', 'one of them comes back');
select is(pg_temp.worth(3, 704) + pg_temp.worth(3, 705), (select max(a.t) from (select sum(x.amount_minor) as t from public.session_sale_allocations x where x.kind = 'use' and x.session_id in (pg_temp.u(704), pg_temp.u(705))) a)::bigint,
          'an unused one: the two classes keep theirs');
select is(pg_temp.today('invoiced_minor') || ' ' || pg_temp.today('not_used_minor'), '-5733 267', 'the corrected receipt counts, and what it left is not used');
select is(pg_temp.correct(1121, '2'), '267', 'the other two come back, one of them used twice');
select is(pg_temp.worth(3, 704) || ' ' || pg_temp.worth(3, 705), '0 0', 'and the two classes keep nothing');
select is(pg_temp.today('invoiced_minor') || ' ' || pg_temp.today('received_minor') || ' ' || pg_temp.today('not_used_minor'), '-6000 -2000 0', 'nothing is left of that receipt');

-- ── beside the margin of an item ──
do $$ declare v text; e uuid; begin
  v := pg_temp.ask(1, 'book_session_once', 1200, pg_temp.u(706)::text, pg_temp.u(204)::text);
  perform pg_temp.put('place', pg_temp.ask(1, 'session_place_settle_v1', 1201, pg_temp.at(pg_temp.u(706), 4)::text, 'invoice')::jsonb #>> '{paid_by,invoice_id}');
  insert into public.events (workspace_id, type, action, actor_member_id, subject_member_id, payload, status, decided_at)
  values (pg_temp.u(101), 'service_charge', 'submitted', pg_temp.u(201), pg_temp.u(204), jsonb_build_object('service_id', pg_temp.u(301), 'quantity', 1, 'amount_cents', 2500), 'confirmed', now()) returning id into e;
  insert into public.ledger_entries (workspace_id, member_id, kind, category, amount_cents, description, period, event_id, vat_percent)
  values (pg_temp.u(101), pg_temp.u(204), 'charge', 'service', 2500, 'Vinyasa', to_char(now(), 'YYYY-MM'), e, 20);
end $$;
select is(pg_temp.today('invoiced_minor'), -3500::bigint, 'a place at 25.00 is invoiced, VAT included');
select is((select r ->> 'revenue_minor' from jsonb_path_query(pg_temp.run_as(1, format('select public.kpi_item_margins(%L, %L, %L)::text', pg_temp.u(101), to_char(now(), 'YYYY-MM'), to_char(now(), 'YYYY-MM')))::jsonb,
             'strict $.**?(@.type() == "object" && exists(@.revenue_minor) && exists(@.item_id))') r where r ->> 'item_id' = pg_temp.u(301)::text limit 1),
          (select public.vat_split_net(i.total_cents, 20)::text from public.invoices i where i.id = pg_temp.got('place')),
          'the same service charged to an account has the same amount net in its margin, and the invoice is not counted there a second time');
select is((select i.lines #>> '{0,commercial,amounts,net_minor}' from public.invoices i where i.id = pg_temp.got('place')), '2083', 'which is what the invoice itself says');

-- ── an invoice voided before anybody used it ──
do $$ begin perform set_config('t.sold', pg_temp.today('invoiced_minor')::text, false);
  perform pg_temp.put('unused', pg_temp.f(pg_temp.ask(1, 'session_entitlement_sell_v1', 1250, pg_temp.u(204)::text, pg_temp.u(901)::text, 'settled', null), 'invoice_id')); end $$;
select is(pg_temp.today('invoiced_minor') - current_setting('t.sold')::bigint, 12000::bigint, 'a pass is sold');
do $$ begin perform pg_temp.run_as(1, format('select public.void_invoice(%L)::text', pg_temp.got('unused'))); end $$;
select is(pg_temp.today('invoiced_minor') || ' ' || pg_temp.today('not_used_minor'), current_setting('t.sold') || ' 2500', 'its invoice is voided: nothing sold and nothing left to use');

-- ── two invoices gathered in one ──
do $$ declare v text; begin
  update public.workspaces set feature_flags = feature_flags || '{"invoiceSettlement": true}' where id = pg_temp.u(101);
  v := pg_temp.ask(1, 'book_session_once', 1260, pg_temp.u(702)::text, pg_temp.u(204)::text);
  perform pg_temp.put('place2', pg_temp.ask(1, 'session_place_settle_v1', 1261, pg_temp.at(pg_temp.u(702), 4)::text, 'invoice')::jsonb #>> '{paid_by,invoice_id}');
  perform set_config('t.sold', pg_temp.today('invoiced_minor')::text, false);
  perform set_config('t.paid', pg_temp.today('received_minor')::text, false);
  perform pg_temp.put('gathered', pg_temp.run_as(1, format('select public.settle_invoices(%L, %L, %L)::text', pg_temp.u(101), pg_temp.u(204), array[pg_temp.got('place'), pg_temp.got('place2')])));
end $$;
select is(pg_temp.today('invoiced_minor')::text, current_setting('t.sold'), 'an invoice that gathers two others invoices nothing more');
set local session_replication_role = replica;
insert into public.invoice_match_payments (workspace_id, company_id, invoice_id, payment_ledger_id, amount_cents, resolution, matched_at)
select i.workspace_id, i.company_id, i.id, gen_random_uuid(), 3000, 'exact', now() from public.invoices i where i.id = pg_temp.got('gathered');
set local session_replication_role = origin;
select is(pg_temp.today('received_minor') - current_setting('t.paid')::bigint, 3000::bigint, 'what is paid on it is received for the classes');
select is((select string_agg(f.amount_minor || ' ' || (f.sale = pg_temp.got('place')) || ' ' || (f.session_ids = array[pg_temp.u(706)]), ', ' order by f.sale = pg_temp.got('place'))
             from public.session_sale_facts(pg_temp.u(101), now() - interval '1 hour', now() + interval '1 hour') f where f.measure = 'received' and f.sale in (pg_temp.got('place'), pg_temp.got('place2'))),
          '1333 false false, 1667 true true', 'each of the two has its part by its amount, with its own class');

-- ── the uses there were before the shares were kept ──
-- A pass of three at 120.00: a class, 60.00 credited, a class. 40.00; 20.00 left for two; 10.00. A membership has no share.
do $$ declare v text; e uuid; begin
  v := pg_temp.ask(1, 'session_entitlement_sell_v1', 1301, pg_temp.u(204)::text, pg_temp.u(901)::text, 'settled', null);
  perform pg_temp.put('old', pg_temp.f(v, 'invoice_id'));
  insert into public.invoice_matches (workspace_id, invoice_id, paid_cents, resolution, status) values (pg_temp.u(101), pg_temp.got('old'), 12000, 'exact', 'confirmed');
  perform pg_temp.ask(4, 'book_session_once', 1302, pg_temp.u(704)::text, pg_temp.u(204)::text);
  perform pg_temp.run_as(1, format('select public.issue_invoice_credit_note_v1(%L, %L, %L, %L::jsonb)::text', pg_temp.u(101), pg_temp.got('old'), pg_temp.u(1303),
    jsonb_build_array(jsonb_build_object('line_id', (select i.lines #>> '{0,commercial,line_id}' from public.invoices i where i.id = pg_temp.got('old')), 'quantity', '0.5'))));
  perform pg_temp.ask(4, 'book_session_once', 1304, pg_temp.u(705)::text, pg_temp.u(204)::text);
end $$;
create function pg_temp.old_shares() returns text language sql as $f$
  select string_agg(a.kind || ' ' || a.basis || ' ' || a.amount_minor, ', ' order by a.written_at, a.kind desc) from public.session_sale_allocations a
    join public.session_bookings b on b.id = a.booking_id where b.member_id = pg_temp.u(204) and a.session_id in (pg_temp.u(704), pg_temp.u(705)) $f$;
create function pg_temp.of_old(p_class int) returns bigint language sql as $f$ select pg_temp.worth(4, p_class) $f$;
select is(pg_temp.of_old(704) || ' ' || pg_temp.of_old(705), '4000 1000', 'as it is written while it happens: 40.00, then half of the 20.00 left');
-- the same, as if nothing had been written: the classes 9 and 7 days ago, the credit 8 days ago
set local session_replication_role = replica;
delete from public.session_sale_allocations where workspace_id = pg_temp.u(101);
update public.session_entitlement_uses x set created_datetime = now() - case b.session_id when pg_temp.u(704) then interval '9 days' else interval '7 days' end
  from public.session_bookings b where b.id = x.booking_id and b.member_id = pg_temp.u(204);
update public.invoices set issued_at = now() - interval '10 days' where id = pg_temp.got('old');
update public.invoices set issued_at = now() - interval '8 days' where credit_of_invoice_id = pg_temp.got('old');
-- the pass of person 2: a sale nobody can read
update public.invoices set lines = '[]'::jsonb where id = pg_temp.got('sale');
set local session_replication_role = origin;
select lives_ok('select public.session_sales_earlier()', 'the uses there were are worked out, one sale nobody can read among them');
select is(pg_temp.old_shares(), 'use earlier 4000, use earlier 1000', 'in the order of time, the credit between the two classes');
select is((select string_agg(distinct a.basis || ' ' || a.amount_minor, ', ') from public.session_sale_allocations a join public.session_bookings b on b.id = a.booking_id
            where b.member_id = pg_temp.u(202)), 'open 0', 'the classes of the sale nobody can read are marked open');
select is(public.session_worth_open(pg_temp.u(702)), array['unreadable'], 'and the class says so');
do $$ begin perform set_config('t.rows', (select count(*)::text from public.session_sale_allocations), false); perform public.session_sales_earlier(); end $$;
select is((select count(*)::text from public.session_sale_allocations), current_setting('t.rows'), 'a second run writes nothing');
update public.session_entitlements e set product = e.product - 'sessions' where e.id = (select x.entitlement_id from public.session_entitlement_uses x join public.session_bookings b on b.id = x.booking_id
  where b.member_id = pg_temp.u(204) and b.session_id = pg_temp.u(705));
select is(public.session_worth_open(pg_temp.u(705)), array['membership'], 'a visit of a membership has no share, and the class says that');

-- ── who may read ──
select is((select string_agg(p.proname, ', ') from pg_proc p where p.pronamespace = 'public'::regnamespace
             and (p.proname like 'session\_sale%' or p.proname in ('session_worth_open', 'session_enrolment_places', 'session_kpi_scope', 'session_class_key', 'require_session_sales'))
             and (has_function_privilege('authenticated', p.oid, 'execute') or has_function_privilege('anon', p.oid, 'execute'))), null, 'no client calls what works the shares out');
create function pg_temp.asks(n int, p_claims jsonb default '{}') returns text language plpgsql as $f$
declare v text := ''; c text; begin
  foreach c in array array['select public.kpi_session_sales(%L, now() - interval ''45 days'', now())::text', 'select public.kpi_session_sale_rows_v1(%L, now() - interval ''45 days'', now(), ''invoiced'')::text'] loop
    perform set_config('request.jwt.claims', (jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2') || p_claims)::text, true);
    set local role authenticated;
    begin execute format(c, pg_temp.u(101)) into v; v := 'answered'; exception when others then v := v || sqlstate || ' '; end;
    reset role;
  end loop;
  return v; end $f$;
select is(pg_temp.asks(2), '42501 42501 ', 'a customer reads neither the amounts nor their rows');
select is(pg_temp.asks(1, '{"client_id": "assistant"}'), '42501 42501 ', 'nor does an assistant in the owner''s name');
select is(pg_temp.asks(5), '42501 42501 ', 'nor the owner of another business');
select is(pg_temp.asks(1), 'answered', 'the owner does');

select * from finish();
rollback;
