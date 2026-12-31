-- SPDX-License-Identifier: AGPL-3.0-or-later
--
-- In France the VAT of goods sold falls due with their delivery, that of services when they are paid, also when one
-- invoice holds both. Each invoice is read twice: from the return (pg_temp.due) and from the books (pg_temp.booked),
-- both as "month tax" in the order of the months.
begin;
select plan(39);

create or replace function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select format('00000000-0000-4000-8000-0000545800%s', lpad(n::text, 2, '0'))::uuid
$f$;
-- a statement as the owner of the businesses: its first value; a refusal stops the test
create or replace function pg_temp.as_owner(p_sql text) returns text language plpgsql as $f$
declare v text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(1), 'role', 'authenticated')::text, true);
  set local role authenticated;
  execute p_sql into v;
  reset role;
  return v;
end
$f$;
-- one line: goods or a service of p_gross cents, its own day, and what it says about a deposit
create or replace function pg_temp.line(p_supply text, p_gross int, p_percent numeric, p_day text, p_deposit jsonb default null)
returns jsonb language sql as $f$
  select jsonb_build_object('kind', 'service', 'label', p_supply, 'quantity', 1, 'amount_cents', p_gross, 'vat_percent', p_percent,
           'vat_category', case when p_percent = 0 then 'O' else 'S' end,
           'commercial', jsonb_build_object('version', 1, 'supply', p_supply, 'tax_facts', jsonb_build_object('tax_point', p_day),
             'amounts', jsonb_build_object('currency', 'EUR', 'net_minor', n.net::text, 'tax_minor', (p_gross - n.net)::text,
                                           'gross_minor', p_gross::text))
             || case when p_deposit is null then '{}'::jsonb else jsonb_build_object('deposit', p_deposit) end)
    from (select round(p_gross / (1 + p_percent / 100))::int as net) n
$f$;
-- an invoice as the app issues it: the server freezes its legal snapshot, unless p_frozen gives one of before
create or replace function pg_temp.invoice(p_ws int, p_number text, p_day date, p_lines jsonb, p_credits text default null, p_frozen jsonb default null)
returns void language sql as $f$
  insert into public.invoices (workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency, member_name,
                               workspace_name, issuer_name, signature, kind, issued_at, vat_totals, credit_of_invoice_id, legal_snapshot)
  select pg_temp.u(p_ws), pg_temp.u(p_ws + 1), pg_temp.u(p_ws + 1), p_number, p_number, p_lines, sum(g.gross)::int, 'EUR', 'M', 'W', 'M', 's', 'full',
         p_day + time '10:00', jsonb_agg(jsonb_build_object('percent', g.percent, 'category', g.category, 'gross_cents', g.gross,
                                                             'net_cents', g.net, 'vat_cents', g.gross - g.net) order by g.percent desc),
         (select i.id from public.invoices i where i.number = p_credits), p_frozen
    from (select (l ->> 'vat_percent')::numeric as percent, l ->> 'vat_category' as category, sum((l ->> 'amount_cents')::int) as gross,
                 sum((l #>> '{commercial,amounts,net_minor}')::int) as net
            from jsonb_array_elements(p_lines) l group by 1, 2) g
$f$;
create or replace function pg_temp.id(p_number text) returns uuid language sql stable as $f$
  select id from public.invoices where number = p_number
$f$;
-- money for an invoice; p_written_off is the day the rest was given up
create or replace function pg_temp.pay(p_number text, p_cents int, p_day date, p_written_off date default null) returns void language sql as $f$
  insert into public.invoice_matches (workspace_id, invoice_id, paid_cents, resolution, matched_at, writeoff_at)
  select i.workspace_id, i.id, p_cents, case when p_cents = i.total_cents then 'exact' else 'under_accepted' end,
         p_day + time '10:00', p_written_off + time '10:00'
    from public.invoices i where i.number = p_number
$f$;
-- the return: "month tax" for each month an invoice is due in, '-' for one that is not due
create or replace function pg_temp.due(p_number text) returns text language sql stable as $f$
  select coalesce(string_agg(x.m || ' ' || x.vat, ', ' order by x.m), '-')
    from (select to_char(a.tax_point, 'YYYY-MM') as m, sum(a.gross_cents - a.net_cents) as vat
            from public.invoices i cross join lateral public.vat_return_amounts(i.workspace_id, '1900-01-01', '9999-12-31') a
           where i.number = p_number and a.invoice_id = i.id group by 1) x
$f$;
-- the books: the tax that reached vat_output in each month, a write-off apart
create or replace function pg_temp.booked(p_number text) returns text language sql stable as $f$
  select coalesce(string_agg(x.m || ' ' || x.vat, ', ' order by x.m), '-')
    from (select left(p ->> 'date', 7) as m, sum((l ->> 'credit_cents')::int - (l ->> 'debit_cents')::int) as vat
            from jsonb_array_elements(current_setting('t.books')::jsonb -> 'postings') p, jsonb_array_elements(p -> 'lines') l
           where p ->> 'document_id' = pg_temp.id(p_number)::text and l ->> 'role' = 'vat_output' and p ->> 'kind' <> 'write_off'
           group by 1) x
$f$;
-- the books: what of an invoice still waits on vat_pending after all its entries
create or replace function pg_temp.waits(p_number text) returns int language sql stable as $f$
  select coalesce(sum((l ->> 'credit_cents')::int - (l ->> 'debit_cents')::int), 0)::int
    from jsonb_array_elements(current_setting('t.books')::jsonb -> 'postings') p, jsonb_array_elements(p -> 'lines') l
   where p ->> 'document_id' = pg_temp.id(p_number)::text and l ->> 'role' = 'vat_pending'
$f$;
create or replace function pg_temp.frozen(p_number text) returns text language sql stable as $f$
  select coalesce(legal_snapshot ->> 'vat_exigibility_goods', '-') from public.invoices where number = p_number
$f$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values (pg_temp.u(1), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'goods-due@deskilo.test', '', now(), now(), now());
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, invoice_legal, vat_regime, feature_flags)
select pg_temp.u(x.n), x.name, x.country, 'EUR', 'Europe/Paris', pg_temp.u(1), x.legal, x.regime,
       '{"moneyTab": true, "invoicing": true, "accountingBook": true, "vatManagement": true, "vatDeclarations": true}'
  from (values (10, 'French', 'FR', '{}'::jsonb, 'vat_registered'), (30, 'By invoices', 'FR', '{"vat_exigibility": "invoice"}', 'vat_registered'),
               (40, 'No VAT', 'FR', '{}', 'not_subject'), (50, 'German', 'DE', '{}', 'vat_registered')) x(n, name, country, legal, regime);
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status)
select pg_temp.u(n + 1), pg_temp.u(n), pg_temp.u(1), true, true, 'active' from unnest(array[10, 30, 40, 50]) n;
insert into public.sites (id, workspace_id, name, legal_id, country_code, is_default) values (pg_temp.u(21), pg_temp.u(10), 'Main', '111', 'FR', true);
delete from public.validation_policies where workspace_id = pg_temp.u(10);
do $f$
declare r record;
begin
  for r in select * from (values ('customers', '411', 'asset'), ('bank', '512', 'asset'), ('revenue', '706', 'income'), ('write_off', '654', 'expense'),
                                 ('vat_output', '44571', 'liability'), ('vat_pending', '44574', 'liability')) x(role, code, kind) loop
    perform pg_temp.as_owner(format('select public.save_book_mapping(%1$L, %2$L, %3$L, (public.save_book_account(%1$L, %2$L, null, %4$L, %4$L, %5$L, true, ''manual'', 0) ->> ''id'')::uuid, ''2020-01-01'', 0)::text',
      pg_temp.u(10), pg_temp.u(21), r.role, r.code, r.kind));
  end loop;
  -- the four examples; the third one's money stops half way
  perform pg_temp.invoice(10, 'GOODS', '2026-12-05', jsonb_build_array(pg_temp.line('goods', 373680, 20, '2026-12-05')));
  perform pg_temp.invoice(10, 'SERVICE', '2026-12-05', jsonb_build_array(pg_temp.line('general', 120000, 20, '2026-12-05')));
  perform pg_temp.pay('SERVICE', 120000, '2027-01-10');
  perform pg_temp.invoice(10, 'MIXED', '2026-12-05', jsonb_build_array(pg_temp.line('goods', 60000, 20, '2026-12-05'), pg_temp.line('general', 60000, 20, '2026-12-05')));
  perform pg_temp.pay('MIXED', 60000, '2027-01-10');
  perform pg_temp.invoice(10, 'DEPOSIT', '2026-11-10', jsonb_build_array(pg_temp.line('goods', 112104, 20, '2026-11-10', '{"role": "asked", "for": "goods"}')));
  perform pg_temp.pay('DEPOSIT', 112104, '2026-11-20');
  -- the deducted line is a copy of the deposit's, its day too
  perform pg_temp.invoice(10, 'FINAL', '2026-12-05', jsonb_build_array(pg_temp.line('goods', 373680, 20, '2026-12-05'),
    pg_temp.line('goods', -112104, 20, '2026-11-10', '{"role": "deducted", "for": "goods"}')));
  perform pg_temp.pay('FINAL', 261576, '2027-01-10');
  -- two rates on both sides, paid in one sum of a part
  perform pg_temp.invoice(10, 'RATES', '2026-12-05', jsonb_build_array(pg_temp.line('goods', 12000, 20, '2026-12-05'), pg_temp.line('goods', 10550, 5.5, '2026-12-05'),
    pg_temp.line('general', 24000, 20, '2026-12-05'), pg_temp.line('general', 11000, 10, '2026-12-05')));
  perform pg_temp.pay('RATES', 30000, '2027-01-10');
  -- credit notes, their lines the credited ones below zero with the day they had
  perform pg_temp.invoice(10, 'GOODS-CN', '2027-01-08', jsonb_build_array(pg_temp.line('goods', -373680, 20, '2026-12-05')), 'GOODS');
  perform pg_temp.invoice(10, 'BEFORE', '2026-12-05', jsonb_build_array(pg_temp.line('goods', 120000, 20, '2026-12-05')), null,
    '{"seller_country": "FR", "vat_exigibility": "payment"}');
  perform pg_temp.invoice(10, 'BEFORE-CN', '2027-01-08', jsonb_build_array(pg_temp.line('goods', -120000, 20, '2026-12-05')), 'BEFORE');
  -- given up after half was paid
  perform pg_temp.invoice(10, 'GIVEN-UP', '2026-12-05', jsonb_build_array(pg_temp.line('goods', 60000, 20, '2026-12-05'), pg_temp.line('general', 60000, 20, '2026-12-05')));
  perform pg_temp.pay('GIVEN-UP', 60000, '2027-01-10', '2027-02-01');
  -- November is filed, then an invoice of December says that the goods left in November
  perform pg_temp.as_owner(format('select public.mark_vat_declaration_submitted(public.save_vat_declaration(%L, ''2026-11-01'', ''2026-11-30''), ''manual'', ''N'')::text', pg_temp.u(10)));
  perform pg_temp.invoice(10, 'EARLIER', '2026-12-05', jsonb_build_array(pg_temp.line('goods', 60000, 20, '2026-11-28')));
  perform pg_temp.invoice(30, 'OPTION', '2026-12-05', jsonb_build_array(pg_temp.line('goods', 60000, 20, '2026-12-05'), pg_temp.line('general', 60000, 20, '2026-12-05')));
  perform pg_temp.invoice(40, 'NO-VAT', '2026-12-05', jsonb_build_array(pg_temp.line('goods', 60000, 0, '2026-12-05'), pg_temp.line('general', 60000, 0, '2026-12-05')));
  perform pg_temp.pay('NO-VAT', 120000, '2027-01-10');
  perform pg_temp.invoice(50, 'GERMAN', '2026-12-05', jsonb_build_array(pg_temp.line('goods', 60000, 20, '2026-12-05'), pg_temp.line('general', 60000, 20, '2026-12-05')));
  perform set_config('t.books', pg_temp.as_owner(format('select public.compute_postings(%L, %L, ''2026-01-01'', ''2027-12-31'')::text', pg_temp.u(10), pg_temp.u(21))), true);
end
$f$;

-- ── what an invoice freezes ──
select is(pg_temp.frozen('MIXED'), 'delivery', 'an invoice of a French seller freezes the day of its goods');
select is(pg_temp.frozen('OPTION') || pg_temp.frozen('GERMAN'), '--', 'a seller who chose invoices and a German seller freeze nothing new');
select is(pg_temp.frozen('GOODS-CN') || ' ' || pg_temp.frozen('BEFORE-CN'), 'delivery -', 'a credit note takes the key of the invoice it credits, or its absence');
select is((select count(*)::int from public.invoices i where i.workspace_id = pg_temp.u(10) and i.number <> 'BEFORE' and i.legal_snapshot ->> 'fingerprint' is distinct from
             encode(extensions.digest(convert_to((i.legal_snapshot - 'fingerprint')::text, 'UTF8'), 'sha256'), 'hex')), 0, 'the fingerprint covers the key');
select is((select count(*)::int from generate_series(date '2026-12-20', date '2027-01-05', interval '1 day') d
            where 1 <> (select count(*) from public.tax_reference t where t.domain = 'tax_point' and t.country = 'FR' and t.key = 'policy'
                           and t.valid_from <= d and (t.valid_to is null or t.valid_to > d))), 0, 'one policy of France is in force on every day');

-- ── the return: the four examples ──
select is(pg_temp.due('GOODS'), '2026-12 62280', 'goods, unpaid: December');
select is(pg_temp.due('SERVICE'), '2027-01 20000', 'a service: when it is paid');
select is(pg_temp.due('MIXED'), '2026-12 10000, 2027-01 5000', 'both, half paid: the goods in December, half of the service in January');
select is(pg_temp.due('DEPOSIT'), '2026-11 18684', 'a deposit on goods: when it is paid');
select is(pg_temp.due('FINAL'), '2026-12 43596', 'the final invoice: the goods less the deposit, on the day of the goods');
-- ── the return: the rest ──
select is(pg_temp.due('RATES'), '2026-12 2550, 2027-01 2606', 'two rates: the goods of each in December, the services by the money');
select is(pg_temp.due('GOODS-CN'), '2027-01 -62280', 'a credit note on goods is due when it is issued');
select is(pg_temp.due('BEFORE') || pg_temp.due('BEFORE-CN'), '--', 'an invoice of before and its credit note wait for the money');
select is(pg_temp.due('OPTION'), '2026-12 20000', 'a seller who chose invoices: all of it in December');
select is(pg_temp.due('GERMAN'), '2026-12 20000', 'a German seller: one rule for both');
select is(pg_temp.due('NO-VAT'), '2026-12 0, 2027-01 0', 'a seller without VAT owes none');
select is(pg_temp.due('EARLIER'), '2026-11 10000', 'goods that left in November are of November');
select is((select string_agg(l.correction || ' ' || l.tax_point || ' ' || (l.gross_cents - l.net_cents), ',') from public.vat_return_lines(pg_temp.u(10), '2026-12-01', '2026-12-31') l
            where l.invoice_id = pg_temp.id('EARLIER')), 'true 2026-11-28 10000', 'November was filed: December corrects it');
select is((select count(*)::int from (select 1 from public.vat_return_amounts(pg_temp.u(10), '1900-01-01', '9999-12-31') a
            group by a.invoice_id, a.tax_point, a.percent, a.category having count(*) > 1) x), 0, 'one row per document, day, rate and category');

-- ── the books say the same ──
select is(pg_temp.booked(n), pg_temp.due(n), 'the books and the return agree: ' || n)
  from unnest(array['GOODS', 'SERVICE', 'MIXED', 'DEPOSIT', 'FINAL', 'RATES', 'GOODS-CN', 'BEFORE', 'EARLIER', 'GIVEN-UP']) n;
select is(pg_temp.waits('MIXED'), 5000, 'the tax of the unpaid half of the service waits');
select is((select string_agg(n || pg_temp.waits(n), ' ') from unnest(array['GOODS', 'SERVICE', 'DEPOSIT', 'FINAL', 'EARLIER', 'GIVEN-UP']) n),
          'GOODS0 SERVICE0 DEPOSIT0 FINAL0 EARLIER0 GIVEN-UP0', 'nothing waits once an invoice is paid, delivered or given up');
select is((select string_agg((l ->> 'role') || ' ' || (l ->> 'debit_cents'), ', ' order by l ->> 'role') from jsonb_array_elements(current_setting('t.books')::jsonb -> 'postings') p,
             jsonb_array_elements(p -> 'lines') l where p ->> 'kind' = 'write_off' and (l ->> 'debit_cents')::int > 0),
          'vat_output 5000, vat_pending 5000, write_off 50000', 'a write-off takes the goods'' part from vat_output, the rest from vat_pending');
select is((select count(*)::int from jsonb_array_elements(current_setting('t.books')::jsonb -> 'postings') p
            where (select sum((l ->> 'debit_cents')::int - (l ->> 'credit_cents')::int) from jsonb_array_elements(p -> 'lines') l) <> 0), 0, 'every entry balances');
select is(current_setting('t.books')::jsonb -> 'blockers', '[]'::jsonb, 'nothing blocks the books');

-- ── turned back without code ──
do $f$
begin
  update public.tax_reference set valid_to = '2026-12-01' where domain = 'tax_point' and country = 'FR' and key = 'policy' and valid_to is not null;
  update public.tax_reference set valid_from = '2026-12-01', valid_to = public.workspace_today(pg_temp.u(10)) where domain = 'tax_point' and country = 'FR' and key = 'policy' and valid_to is null;
  insert into public.tax_reference (domain, country, key, valid_from, value, source, confirmed)
  select 'tax_point', 'FR', 'policy', public.workspace_today(pg_temp.u(10)), t.value - 'goods', 'a test', false from public.tax_reference t
   where t.domain = 'tax_point' and t.country = 'FR' and t.key = 'policy' and t.value ? 'goods';
  perform pg_temp.invoice(10, 'AFTER', '2026-12-05', jsonb_build_array(pg_temp.line('goods', 60000, 20, '2026-12-05'), pg_temp.line('general', 60000, 20, '2026-12-05')));
  perform pg_temp.pay('AFTER', 60000, '2027-01-10');
end
$f$;
select is(pg_temp.frozen('AFTER') || ' ' || pg_temp.due('AFTER'), '- 2027-01 10000', 'a version without the key: the next invoice has one rule');
select is(pg_temp.due('MIXED'), '2026-12 10000, 2027-01 5000', 'and an earlier invoice keeps two');

-- ── what stays inside the server, and the shape of the row ──
select ok(not public.tax_reference_valid('tax_point', '{"standard":"receipt","invoice_option":true,"cash_option":false,"cash_backstop":"none","goods":"payment"}'), 'goods has one value: delivery');
select is((select count(*)::int from pg_proc p where p.pronamespace = 'public'::regnamespace
             and p.proname in ('vat_goods_tax_point', 'invoice_legal_snapshot_credited', 'invoice_line_due_at_delivery', 'vat_goods_due', 'vat_return_parts', 'posting_delivery_vat', 'posting_sale_by_tax_point')
             and not has_function_privilege('authenticated', p.oid, 'execute') and not has_function_privilege('anon', p.oid, 'execute')), 7, 'the new functions are closed to people');
select is((select count(*)::int from public.tax_reference t where t.domain = 'exemption_text' and t.country = 'FR' and t.key = 'exigibility_receipts_services'), 1,
          'France has the words for an invoice that also holds goods');
select * from finish();
rollback;
