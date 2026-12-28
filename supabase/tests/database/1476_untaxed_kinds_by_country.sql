-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The returns of Germany, France, Switzerland, the United Kingdom and Italy state each kind of sale without VAT as their form asks for it.
-- test/features/money/untaxed_kinds_boxes_test.dart reads the documents, the payments and the parts below and expects the same of the
-- app, with the box of each kind. Rolled back.
begin;
select plan(32);

create function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select format('00000000-0000-4000-8000-00001476%s', lpad(n::text, 4, '0'))::uuid
$f$;
-- the workspace of the business in p_country
create function pg_temp.w(p_country text) returns uuid language sql immutable as $f$
  select pg_temp.u(10 + array_position(array['DE', 'FR', 'CH', 'GB', 'IT'], p_country))
$f$;
-- the owner of that business
create function pg_temp.member(p_country text) returns uuid language sql immutable as $f$
  select pg_temp.u(20 + array_position(array['DE', 'FR', 'CH', 'GB', 'IT'], p_country))
$f$;
do $$
declare c text;
begin
  insert into auth.users (id, email) values (pg_temp.u(1), 'kinds-by-country@example.test');
  foreach c in array array['DE', 'FR', 'CH', 'GB', 'IT'] loop
    insert into public.workspaces (id, name, country_code, currency_code, timezone, vat_regime, created_by, invoice_legal)
      values (pg_temp.w(c), 'Space ' || c, c, case c when 'CH' then 'CHF' when 'GB' then 'GBP' else 'EUR' end, 'UTC', 'vat_registered', pg_temp.u(1), '{"vat_tax_point": "invoice"}');
    insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status)
      values (pg_temp.member(c), pg_temp.w(c), pg_temp.u(1), true, true, 'active');
  end loop;
end $$;

-- an invoice of the business in p_country, or a credit note where it comes to less than nothing, for a customer in p_buyer
create function pg_temp.invoice(p_country text, p_number text, p_day date, p_buyer text, p_lines text, p_snapshot jsonb) returns void language sql as $f$
  with words as (
    select n, split_part(l, ' ', 1) as category, split_part(l, ' ', 2) as supply, split_part(l, ' ', 3)::int as net,
           split_part(l, ' ', 4)::numeric as percent, nullif(split_part(l, ' ', 5), '-') as place, nullif(split_part(l, ' ', 6), '') as delivered
      from unnest(string_to_array(p_lines, ', ')) with ordinality t(l, n)
  ), priced as (
    select w.*, round(w.net * (1 + w.percent / 100))::int as gross from words w
  )
  insert into public.invoices (workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency, member_name,
                               workspace_name, issuer_name, signature, kind, issued_at, vat_totals, parties, legal_snapshot)
  select pg_temp.w(p_country), pg_temp.member(p_country), pg_temp.member(p_country), p_number, p_number,
         jsonb_agg(jsonb_build_object('kind', 'service', 'label', p.supply, 'quantity', 1, 'amount_cents', p.gross, 'vat_percent', p.percent, 'vat_category', p.category,
           'commercial', jsonb_build_object('version', 1, 'supply', case p.supply when 'deposit' then 'general' else p.supply end,
             'tax_facts', case when p.delivered is null then '{}'::jsonb else jsonb_build_object('tax_point', p.delivered) end,
             'amounts', jsonb_build_object('currency', 'EUR', 'net_minor', p.net::text, 'tax_minor', (p.gross - p.net)::text, 'gross_minor', p.gross::text))
             || case when p.place is null then '{}'::jsonb else jsonb_build_object('place_country', p.place) end
             || case when p.supply = 'deposit' then '{"deposit": {"role": "asked", "for": "general"}}'::jsonb else '{}'::jsonb end) order by p.n),
         sum(p.gross)::int, 'EUR', 'M', 'W', 'M', 's', 'full', p_day + time '10:00',
         (select jsonb_agg(jsonb_build_object('percent', g.percent, 'category', g.category, 'gross_cents', g.gross, 'net_cents', g.net, 'vat_cents', g.gross - g.net) order by g.percent desc, g.category collate "C")
            from (select x.percent, x.category, sum(x.gross) as gross, sum(x.net) as net from priced x group by 1, 2) g),
         jsonb_build_object('buyer', jsonb_build_object('name', 'B', 'country', p_buyer)), jsonb_build_object('seller_country', p_country) || p_snapshot
    from priced p
$f$;
-- the parts of a document: day, rate, category, amount and net
create function pg_temp.parts(p_country text, p_number text) returns text language sql stable as $f$
  select string_agg(concat_ws(' ', a.tax_point, a.percent, a.category, a.gross_cents, a.net_cents), ', '
                    order by a.tax_point, a.percent desc, a.category collate "C")
    from public.invoices i cross join lateral public.vat_return_amounts(i.workspace_id, '1900-01-01', '9999-12-31') a
   where i.number = p_number and i.workspace_id = pg_temp.w(p_country) and a.invoice_id = i.id
$f$;
-- the rows of the return of a quarter: category and net, a correction of an earlier return marked with c
create function pg_temp.returned(p_country text, p_from date, p_to date) returns text language sql volatile as $f$
  select string_agg(concat_ws(' ', case when (x ->> 'correction')::boolean then 'c' end, x ->> 'category', x ->> 'net_cents'), ', '
                    order by coalesce((x ->> 'correction')::boolean, false), x ->> 'category' collate "C")
    from public.vat_return_summary(pg_temp.w(p_country), p_from, p_to) s, jsonb_array_elements(s.lines) x
$f$;

-- The documents every one of the businesses has in the first quarter, for a customer in the country named, = for its own: category, what
-- is sold, cents before VAT, rate, country of the building.
create temporary table documents (number text, day date, buyer text, lines text);
insert into documents values
  ('GOODS-OUT', '2026-02-02', 'US', 'G goods 40000 0 -'),
  ('GOODS-OUT-C', '2026-03-02', 'US', 'G goods -4000 0 -'),
  ('SERVICE-OUT', '2026-02-03', 'US', 'G general 25000 0 -'),
  ('SERVICE-OUT-C', '2026-03-03', 'US', 'G general -2500 0 -'),
  ('GOODS-UNION', '2026-02-04', 'NL', 'AE goods 15000 0 -'),
  ('GOODS-UNION-C', '2026-03-04', 'NL', 'AE goods -1500 0 -'),
  ('SERVICE-UNION', '2026-02-05', 'NL', 'AE general 12000 0 -'),
  ('SERVICE-UNION-C', '2026-03-05', 'NL', 'AE general -1200 0 -'),
  ('HOME', '2026-02-06', '=', 'AE property 9000 0 -'),
  ('HOME-C', '2026-03-06', '=', 'AE property -900 0 -'),
  ('BUILDING', '2026-02-07', 'NL', 'AE property 30000 0 NL'),
  ('BUILDING-C', '2026-03-07', 'NL', 'AE property -3000 0 NL'),
  ('BUILDING-OUT', '2026-02-08', 'US', 'G property 7000 0 US'),
  ('BUILDING-OUT-C', '2026-03-08', 'US', 'G property -700 0 US'),
  ('EXEMPT', '2026-02-09', '=', 'E general 5000 0 -'),
  ('EXEMPT-C', '2026-03-09', '=', 'E general -500 0 -'),
  ('ZERO', '2026-02-10', '=', 'Z goods 3000 0 -'),
  ('ZERO-C', '2026-03-10', '=', 'Z goods -300 0 -');
select pg_temp.invoice(c, d.number, d.day, replace(d.buyer, '=', c), d.lines, '{}')
  from unnest(array['DE', 'FR', 'CH', 'GB', 'IT']) c, documents d;

-- In France the goods are due on their day and the rest with the money; the last word of a line is the day of its goods. In Germany a
-- deposit is due with its money.
select pg_temp.invoice('FR', 'UNION-PARTS', '2026-04-08', 'NL', 'AE goods 20001 0 - 2026-04-20, AE goods 3000 0 -, AE general 10002 0 -, AE property 6000 0 NL', '{"vat_exigibility": "payment", "vat_exigibility_goods": "delivery"}');
select pg_temp.invoice('FR', 'OUT-PARTS', '2026-04-09', 'US', 'G goods 20001 0 -, G general 10002 0 -, G property 6000 0 US, S general 10000 20 -, S goods 5000 20 -', '{"vat_exigibility": "payment", "vat_exigibility_goods": "delivery"}');
select pg_temp.invoice('FR', 'OUT-PARTS-C', '2026-08-03', 'US', 'G goods -2001 0 -, G general -1002 0 -', '{"vat_exigibility": "payment", "vat_exigibility_goods": "delivery"}');
select pg_temp.invoice('DE', 'DEPOSIT', '2026-04-10', 'US', 'G deposit 25000 0 -', '{}');
create temporary table payments (country text, number text, cents int, day date);
insert into payments values
  ('FR', 'UNION-PARTS', 13000, '2026-05-11'),
  ('FR', 'UNION-PARTS', 26003, '2026-07-10'),
  ('FR', 'OUT-PARTS', 7001, '2026-05-11'),
  ('FR', 'OUT-PARTS', 47002, '2026-07-10'),
  ('DE', 'DEPOSIT', 10000, '2026-05-11'),
  ('DE', 'DEPOSIT', 15000, '2026-07-10');
insert into public.invoice_matches (workspace_id, invoice_id, paid_cents, resolution, matched_at)
  select i.workspace_id, i.id, i.total_cents, 'exact', '2026-07-10 10:00'
    from public.invoices i where (i.workspace_id, i.number) in (select pg_temp.w(p.country), p.number from payments p);
do $$
declare
  p record;
  v_entry uuid;
begin
  for p in select i.workspace_id, i.member_id, i.id, x.cents, x.day from payments x
             join public.invoices i on i.workspace_id = pg_temp.w(x.country) and i.number = x.number order by x.day
  loop
    insert into public.ledger_entries (workspace_id, member_id, kind, category, amount_cents, description, period)
      values (p.workspace_id, p.member_id, 'credit', 'payment', p.cents, 'transfer', to_char(p.day, 'YYYY-MM')) returning id into v_entry;
    insert into public.invoice_match_payments (workspace_id, invoice_id, payment_ledger_id, amount_cents, resolution, matched_at)
      values (p.workspace_id, p.id, v_entry, p.cents, 'exact', p.day + time '10:00');
  end loop;
end $$;

-- ── the kinds of the first quarter ──
select is(pg_temp.returned('DE', '2026-01-01', '2026-03-31'), 'AE 10800, E 4500, G 22500, K 13500, O 33300, Z 36000, domestic_reverse 8100, domestic_zero 2700', 'Germany');
select is(pg_temp.returned('FR', '2026-01-01', '2026-03-31'), 'AE 10800, E 4500, G 36000, K 13500, O 55800, Z 2700, domestic_reverse 8100', 'France');
select is(pg_temp.returned('CH', '2026-01-01', '2026-03-31'), 'AE 32400, E 4500, G 36000, O 55800, Z 2700', 'Switzerland');
select is(pg_temp.returned('GB', '2026-01-01', '2026-03-31'), 'AE 32400, E 4500, G 58500, O 33300, Z 2700', 'the United Kingdom');
select is(pg_temp.returned('IT', '2026-01-01', '2026-03-31'), 'AE 32400, E 4500, G 58500, O 33300, Z 2700', 'Italy');
select is((select s.total_net_cents from public.vat_return_summary(pg_temp.w(c), '2026-01-01', '2026-03-31') s)::bigint, 131400::bigint, c || ': they come to the documents, work abroad with them')
  from unnest(array['DE', 'FR', 'CH', 'GB', 'IT']) c;

-- ── the days of the money and of the goods ──
select is(pg_temp.parts('FR', 'UNION-PARTS'), '2026-04-20 0 K 23001 23001, 2026-05-11 0 AE 3334 3334, 2026-05-11 0 O 2000 2000, 2026-07-10 0 AE 6668 6668, 2026-07-10 0 O 4000 4000', 'France: goods inside the Union on their day, the rest with the money');
select is(pg_temp.parts('FR', 'OUT-PARTS'), '2026-04-09 20 S 6000 5000, 2026-04-09 0 G 20001 20001, 2026-05-11 20 S 1555 1296, 2026-05-11 0 O 2075 2075, 2026-07-10 20 S 10445 8704, 2026-07-10 0 O 13927 13927', 'France: the same outside the Union, beside taxed goods and services');
select is(pg_temp.parts('FR', 'OUT-PARTS-C'), '2026-08-03 0 G -2001 -2001', 'France: the goods of the credit note when it is issued, the rest waits until it is paid back');
select is(pg_temp.parts('DE', 'DEPOSIT'), '2026-05-11 0 G 10000 10000, 2026-07-10 0 G 15000 15000', 'Germany: a deposit for a service abroad on the days of its money');
-- without the kinds each document has the same amount on the same day at the same rate
create temporary table kept as select p.invoice_id, p.tax_point, p.percent, p.at_delivery, sum(p.gross_cents) as gross, sum(p.net_cents) as net
  from unnest(array['DE', 'FR']) c, public.vat_return_parts(pg_temp.w(c), '1900-01-01', '9999-12-31') p group by 1, 2, 3, 4;
create function pg_temp.states_apart_off() returns void language sql as $f$
  create or replace function public.vat_return_states_apart(p_country text) returns boolean language sql immutable set search_path = public as 'select false'
$f$;
do $$ begin
  create temporary table states as select pg_get_functiondef('public.vat_return_states_apart(text)'::regprocedure) as def;
  perform pg_temp.states_apart_off();
end $$;
select is((select count(*) from (select p.invoice_id, p.tax_point, p.percent, p.at_delivery, sum(p.gross_cents), sum(p.net_cents)
    from unnest(array['DE', 'FR']) c, public.vat_return_parts(pg_temp.w(c), '1900-01-01', '9999-12-31') p group by 1, 2, 3, 4 except select * from kept) x), 0::bigint,
  'every sum is what it is without the kinds');
select is((select string_agg(distinct p.category collate "C", ',' order by p.category collate "C") from public.vat_return_parts(pg_temp.w('FR'), '1900-01-01', '9999-12-31') p), 'AE,E,G,S,Z,abroad', 'and there the kinds were not told apart');
do $$ begin execute (select def from states); end $$;

-- ── a return filed under the categories of the documents, work on buildings abroad in no box ──
do $$
declare
  c text;
  v_id uuid;
begin
  foreach c in array array['DE', 'FR', 'CH', 'GB', 'IT'] loop
    v_id := gen_random_uuid();
    perform set_config('deskilo.vat_return_writer', 'compute:' || v_id, true);
    insert into public.vat_declarations (id, workspace_id, period_start, period_end, status, lines, total_net_cents, total_vat_cents, currency, invoice_count)
    values (v_id, pg_temp.w(c), '2026-01-01', '2026-03-31', 'prepared', '[]', 0, 0, 'EUR', 18);
    perform set_config('deskilo.vat_return_writer', 'file:' || v_id, true);
    insert into public.vat_return_entries (workspace_id, declaration_id, direction, invoice_id, tax_point, percent, category, credit_note, correction, gross_cents, net_cents)
    select pg_temp.w(c), v_id, 'output', a.invoice_id, a.tax_point, a.percent,
           case when public.invoice_line_abroad(i.lines -> 0) then 'abroad' else i.lines #>> '{0,vat_category}' end,
           a.credit_note, false, a.gross_cents, a.net_cents
      from public.vat_return_amounts(pg_temp.w(c), '2026-01-01', '2026-03-31') a join public.invoices i on i.id = a.invoice_id;
    update public.vat_declarations set status = 'filed', submitted_at = '2026-04-10', submitted_channel = 'manual', submitted_receipt = 'R' where id = v_id;
    perform set_config('deskilo.vat_return_writer', '', true);
  end loop;
end $$;
select is((select string_agg(distinct e.category collate "C", ',' order by e.category collate "C") from public.vat_return_entries e where e.workspace_id = pg_temp.w('DE')), 'AE,E,G,Z,abroad', 'filed under the old names');
select ok(coalesce(pg_temp.returned(c, '2026-04-01', '2026-06-30'), '') !~ '(^|, )c ', c || ': the next return corrects nothing for the new names')
  from unnest(array['DE', 'FR', 'CH', 'GB', 'IT']) c;
do $$ begin
  alter table public.invoices disable trigger user;
  update public.invoices set voided_at = '2026-05-01' where number in ('GOODS-UNION-C', 'BUILDING-C') and workspace_id = pg_temp.w('DE');
  alter table public.invoices enable trigger user;
end $$;
select is(pg_temp.returned('DE', '2026-04-01', '2026-06-30'), 'G 10000, c AE 1500, c abroad 3000', 'a document voided since is corrected where it was declared');

-- ── the one table of the kinds ──
select is((select string_agg(c, ',' order by c) from unnest(array['AT', 'BE', 'CA', 'CH', 'DE', 'ES', 'FR', 'GB', 'IE', 'IT', 'PL', 'RO', 'US', '']) c where public.vat_return_states_apart(c)),
  'CH,DE,ES,FR,GB,IT', 'the countries whose return tells the kinds apart');
select is((select string_agg(public.vat_return_untaxed_category(l, b, 'ES'), ',' order by n) from (values (1, '{"vat_category": "G", "commercial": {"supply": "goods"}}'::jsonb, 'US'),
  (2, '{"vat_category": "G"}', 'US'), (3, '{"vat_category": "AE", "commercial": {"supply": "goods"}}', 'NL'), (4, '{"vat_category": "AE"}', 'ES'), (5, '{"vat_category": "Z"}', 'ES')) x(n, l, b)),
  'Z,G,AE,domestic_reverse,Z', 'Spain is as it was');
select is(public.vat_return_untaxed_category('{"vat_category": "AE", "commercial": {"supply": "goods"}}', '', 'DE'), 'domestic_reverse', 'goods without a country of the customer: sold at home');
select is(public.vat_return_untaxed_category('{"vat_category": "AE"}', '', 'FR'), 'AE', 'a service without one stays inside the Union');
select is(public.vat_return_untaxed_category('{"vat_category": "AE", "commercial": {"deposit": {"for": "goods"}}}', 'NL', 'DE'), 'K', 'a deposit is what it is for');
select is(public.vat_return_untaxed_category('{"vat_category": "G", "commercial": {"supply": "goods"}}', 'US', ''), 'G', 'a country without a row keeps the category of the line');
select is(public.vat_return_untaxed_category('{}', 'DE', 'DE'), '', 'a line without a category has none');
select is(to_regprocedure('public.vat_return_untaxed_category(jsonb,text)'), null, 'the function that knew Spain alone is gone');
select ok(not has_function_privilege('authenticated', 'public.vat_return_untaxed_category(jsonb,text,text)', 'execute')
  and not has_function_privilege('anon', 'public.vat_return_untaxed_category(jsonb,text,text)', 'execute')
  and not has_function_privilege('authenticated', 'public.vat_return_states_apart(text)', 'execute')
  and not has_function_privilege('authenticated', 'public.vat_untaxed_kind_names(text)', 'execute')
  and not has_function_privilege('authenticated', 'public.vat_return_parts(uuid,date,date)', 'execute'), 'nobody calls them from outside');

select * from finish();
rollback;
