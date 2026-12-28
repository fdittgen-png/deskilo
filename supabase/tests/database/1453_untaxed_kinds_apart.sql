-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The Spanish return states sales without VAT by their kind: exported goods (Z), what is not subject by the rules of location (G, O),
-- sales inside the Union (AE) and the reverse charge to a customer in Spain (domestic_reverse). A country whose form tells no kinds apart
-- gets the rows it got; the others have a test of their own (1476).
-- test/features/money/es_return_boxes_test.dart reads the documents and the parts below and expects the same of the app. Rolled back.
begin;
select plan(26);

create function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select format('00000000-0000-4000-8000-00001450%s', lpad(n::text, 4, '0'))::uuid
$f$;
do $$ begin
  insert into auth.users (id, email) values (pg_temp.u(1), 'kinds@example.test');
  insert into public.workspaces (id, name, country_code, currency_code, timezone, vat_regime, created_by) values (pg_temp.u(10), 'Espacio', 'ES', 'EUR', 'UTC', 'vat_registered', pg_temp.u(1));
  insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values (pg_temp.u(11), pg_temp.u(10), pg_temp.u(1), true, true, 'active');
end $$;

-- an invoice, or a credit note where it comes to less than nothing, for a customer in p_buyer
create function pg_temp.invoice(p_number text, p_day date, p_buyer text, p_lines text) returns void language sql as $f$
  with words as (
    select n, split_part(l, ' ', 1) as category, split_part(l, ' ', 2) as supply, split_part(l, ' ', 3)::int as net,
           split_part(l, ' ', 4)::numeric as percent, nullif(split_part(l, ' ', 5), '-') as place
      from unnest(string_to_array(p_lines, ', ')) with ordinality t(l, n)
  ), priced as (
    select w.*, round(w.net * (1 + w.percent / 100))::int as gross from words w
  )
  insert into public.invoices (workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency, member_name,
                               workspace_name, issuer_name, signature, kind, issued_at, vat_totals, parties, legal_snapshot)
  select pg_temp.u(10), pg_temp.u(11), pg_temp.u(11), p_number, p_number,
         jsonb_agg(jsonb_build_object('kind', 'service', 'label', p.supply, 'quantity', 1, 'amount_cents', p.gross, 'vat_percent', p.percent, 'vat_category', p.category,
           'commercial', jsonb_build_object('version', 1, 'supply', p.supply, 'tax_facts', '{}'::jsonb, 'amounts', jsonb_build_object('currency', 'EUR',
             'net_minor', p.net::text, 'tax_minor', (p.gross - p.net)::text, 'gross_minor', p.gross::text))
             || case when p.place is null then '{}'::jsonb else jsonb_build_object('place_country', p.place) end) order by p.n),
         sum(p.gross)::int, 'EUR', 'M', 'W', 'M', 's', 'full', p_day + time '10:00',
         (select jsonb_agg(jsonb_build_object('percent', g.percent, 'category', g.category, 'gross_cents', g.gross, 'net_cents', g.net, 'vat_cents', g.gross - g.net) order by g.percent desc)
            from (select x.percent, x.category, sum(x.gross) as gross, sum(x.net) as net from priced x group by 1, 2) g),
         jsonb_build_object('buyer', jsonb_build_object('name', 'B', 'country', p_buyer)), '{"seller_country": "ES"}'
    from priced p
$f$;
-- the parts of a document: day, rate, category, amount and net
create function pg_temp.parts(p_number text) returns text language sql stable as $f$
  select string_agg(concat_ws(' ', a.tax_point, a.percent, a.category, a.gross_cents, a.net_cents), ', '
                    order by a.tax_point, a.percent desc, a.category collate "C")
    from public.invoices i cross join lateral public.vat_return_amounts(i.workspace_id, '1900-01-01', '9999-12-31') a
   where i.number = p_number and i.workspace_id = pg_temp.u(10) and a.invoice_id = i.id
$f$;
-- the rows of the return of a quarter: category and net, a correction of an earlier return marked with c
create function pg_temp.returned(p_from date, p_to date) returns text language sql volatile as $f$
  select string_agg(concat_ws(' ', case when (x ->> 'correction')::boolean then 'c' end, x ->> 'category', x ->> 'net_cents'), ', '
                    order by coalesce((x ->> 'correction')::boolean, false), x ->> 'category' collate "C")
    from public.vat_return_summary(pg_temp.u(10), p_from, p_to) s, jsonb_array_elements(s.lines) x
$f$;

-- the documents of the first quarter; what is after the customer: category, what is sold, cents before VAT, rate, country of the building
select pg_temp.invoice('GOODS-OUT', '2026-02-02', 'CH', 'G goods 40000 0 -');
select pg_temp.invoice('GOODS-OUT-C', '2026-03-02', 'CH', 'G goods -4000 0 -');
select pg_temp.invoice('SERVICE-OUT', '2026-02-03', 'CH', 'G general 25000 0 -');
select pg_temp.invoice('SERVICE-OUT-C', '2026-03-03', 'CH', 'G general -2500 0 -');
select pg_temp.invoice('GOODS-UNION', '2026-02-04', 'DE', 'AE goods 15000 0 -');
select pg_temp.invoice('GOODS-UNION-C', '2026-03-04', 'DE', 'AE goods -1500 0 -');
select pg_temp.invoice('SERVICE-UNION', '2026-02-05', 'DE', 'AE general 12000 0 -');
select pg_temp.invoice('SERVICE-UNION-C', '2026-03-05', 'DE', 'AE general -1200 0 -');
select pg_temp.invoice('BUILDING', '2026-02-06', 'DE', 'AE property 30000 0 DE');
select pg_temp.invoice('BUILDING-C', '2026-03-06', 'DE', 'AE property -3000 0 DE');
select pg_temp.invoice('BUILDING-OUT', '2026-02-07', 'CH', 'G property 7000 0 CH');
select pg_temp.invoice('BUILDING-OUT-C', '2026-03-07', 'CH', 'G property -700 0 CH');
select pg_temp.invoice('HOME', '2026-02-08', 'ES', 'AE general 9000 0 -');
select pg_temp.invoice('HOME-C', '2026-03-08', 'ES', 'AE general -900 0 -');
select pg_temp.invoice('BOTH', '2026-02-09', 'CH', 'G goods 10001 0 -, G general 5002 0 -');
select pg_temp.invoice('BOTH-C', '2026-03-09', 'CH', 'G goods -1001 0 -, G general -502 0 -');
-- the second quarter: every kind beside a taxed line, paid in parts before the service is done
select pg_temp.invoice('PARTS', '2026-06-20', 'CH', 'S general 10000 21 -, G goods 10001 0 -, G general 5002 0 -, G property 3000 0 CH');
insert into public.invoice_matches (workspace_id, invoice_id, paid_cents, resolution, matched_at)
  select workspace_id, id, 30103, 'exact', '2026-06-25 10:00' from public.invoices where number = 'PARTS' and workspace_id = pg_temp.u(10);
do $$
declare
  p record;
  v_entry uuid;
begin
  for p in select i.workspace_id, i.member_id, i.id, x.cents, x.day from public.invoices i,
      (values (3333, date '2026-04-10'), (7001, date '2026-05-11'), (19769, date '2026-06-25')) x(cents, day)
     where i.number = 'PARTS' and i.workspace_id = pg_temp.u(10)
  loop
    insert into public.ledger_entries (workspace_id, member_id, kind, category, amount_cents, description, period)
      values (p.workspace_id, p.member_id, 'credit', 'payment', p.cents, 'transfer', to_char(p.day, 'YYYY-MM')) returning id into v_entry;
    insert into public.invoice_match_payments (workspace_id, invoice_id, payment_ledger_id, amount_cents, resolution, matched_at)
      values (p.workspace_id, p.id, v_entry, p.cents, 'exact', p.day + time '10:00');
  end loop;
end $$;

-- ── what each document is to the return ──
select is(pg_temp.parts('GOODS-OUT'), '2026-02-02 0 Z 40000 40000', 'exported goods');
select is(pg_temp.parts('GOODS-OUT-C'), '2026-03-02 0 Z -4000 -4000', 'their credit note');
select is(pg_temp.parts('SERVICE-OUT'), '2026-02-03 0 G 25000 25000', 'a service outside the Union');
select is(pg_temp.parts('GOODS-UNION'), '2026-02-04 0 AE 15000 15000', 'goods inside the Union');
select is(pg_temp.parts('SERVICE-UNION'), '2026-02-05 0 AE 12000 12000', 'a service inside the Union');
select is(pg_temp.parts('BUILDING'), '2026-02-06 0 O 30000 30000', 'work on a building abroad');
select is(pg_temp.parts('BUILDING-OUT'), '2026-02-07 0 O 7000 7000', 'the same outside the Union');
select is(pg_temp.parts('HOME'), '2026-02-08 0 domestic_reverse 9000 9000', 'a reverse charge at home');
select is(pg_temp.parts('HOME-C'), '2026-03-08 0 domestic_reverse -900 -900', 'its credit note');
select is(pg_temp.parts('BOTH'), '2026-02-09 0 G 5002 5002, 2026-02-09 0 Z 10001 10001', 'goods and a service on one invoice');
select is(pg_temp.parts('BOTH-C'), '2026-03-09 0 G -502 -502, 2026-03-09 0 Z -1001 -1001', 'and their credit note');
select is(pg_temp.parts('PARTS'), '2026-04-10 21 S 1340 1107, 2026-04-10 0 G 554 554, 2026-04-10 0 O 332 332, 2026-04-10 0 Z 1107 1107, 2026-05-11 21 S 2814 2326, 2026-05-11 0 G 1163 1163, 2026-05-11 0 O 698 698, 2026-05-11 0 Z 2326 2326, 2026-06-20 21 S 7946 6567, 2026-06-20 0 G 3285 3285, 2026-06-20 0 O 1970 1970, 2026-06-20 0 Z 6568 6568', 'paid in parts, each kind comes to its line');
-- ── the return, and what stays as it was ──
select is(pg_temp.returned('2026-01-01', '2026-03-31'), 'AE 24300, G 27000, O 33300, Z 45000, domestic_reverse 8100', 'the kinds of the first quarter');
select is((select s.total_net_cents from public.vat_return_summary(pg_temp.u(10), '2026-01-01', '2026-03-31') s)::bigint,
  (select sum(i.total_cents) from public.invoices i where i.workspace_id = pg_temp.u(10) and i.issued_at < '2026-04-01'), 'they come to the documents');
create temporary table spain as select a.invoice_id, a.tax_point, a.percent, sum(a.gross_cents) as gross, sum(a.net_cents) as net
  from public.vat_return_amounts(pg_temp.u(10), '1900-01-01', '9999-12-31') a group by 1, 2, 3;
create temporary table others (country text, invoice_id uuid, tax_point date, percent numeric, category text, gross bigint, net bigint);
do $$
declare v_country text;
begin
  -- a business that has issued a document keeps its country; here one set of documents is asked for each country
  alter table public.workspaces disable trigger user;
  for v_country in select distinct t.country from public.tax_reference t where not public.vat_return_states_apart(t.country) and t.country <> '*' loop
    update public.workspaces set country_code = v_country where id = pg_temp.u(10);
    insert into others select v_country, a.invoice_id, a.tax_point, a.percent, a.category, a.gross_cents, a.net_cents
      from public.vat_return_amounts(pg_temp.u(10), '1900-01-01', '9999-12-31') a;
  end loop;
  -- Germany dates a service as Spain does, so its days are the same
  update public.workspaces set country_code = 'DE' where id = pg_temp.u(10);
end $$;
select ok((select count(distinct o.country) from others o) > 5, 'every country with a tax reference is asked');
select is((select string_agg(distinct o.country, ',') from others o where o.category not in ('S', 'AE', 'G', 'abroad')), null, 'no other country gets a category it did not have');
select is((select string_agg(distinct o.country, ',') from others o join public.invoices i on i.id = o.invoice_id
            where i.number = 'BOTH' and (o.category, o.gross) is distinct from ('G', 15003::bigint)), null, 'goods and services stay one amount in each of them');
select is((select count(*) from (select a.invoice_id, a.tax_point, a.percent, sum(a.gross_cents), sum(a.net_cents)
    from public.vat_return_amounts(pg_temp.u(10), '1900-01-01', '9999-12-31') a group by 1, 2, 3 except select * from spain) x), 0::bigint,
  'and the sums per document, day and rate are those of the return with the kinds');
update public.workspaces set country_code = 'ES' where id = pg_temp.u(10);
alter table public.workspaces enable trigger user;

-- ── a return filed under the old categories ──
do $$ begin
  perform set_config('deskilo.vat_return_writer', 'compute:' || pg_temp.u(20), true);
  insert into public.vat_declarations (id, workspace_id, period_start, period_end, status, lines, total_net_cents, total_vat_cents, currency, invoice_count)
  values (pg_temp.u(20), pg_temp.u(10), '2026-01-01', '2026-03-31', 'prepared', '[]', 0, 0, 'EUR', 16);
  perform set_config('deskilo.vat_return_writer', 'file:' || pg_temp.u(20), true);
  insert into public.vat_return_entries (workspace_id, declaration_id, direction, invoice_id, tax_point, percent, category, credit_note, correction, gross_cents, net_cents)
  select pg_temp.u(10), pg_temp.u(20), 'output', a.invoice_id, a.tax_point, a.percent,
         case a.category when 'Z' then 'G' when 'O' then 'abroad' when 'domestic_reverse' then 'AE' else a.category end,
         a.credit_note, false, a.gross_cents, a.net_cents
    from public.vat_return_amounts(pg_temp.u(10), '2026-01-01', '2026-03-31') a;
  update public.vat_declarations set status = 'filed', submitted_at = '2026-04-10', submitted_channel = 'manual', submitted_receipt = 'R' where id = pg_temp.u(20);
  perform set_config('deskilo.vat_return_writer', '', true);
end $$;
select is(pg_temp.returned('2026-04-01', '2026-06-30'), 'G 5002, O 3000, S 10000, Z 10001', 'the next return corrects nothing for the new names');
do $$ begin
  alter table public.invoices disable trigger user;
  update public.invoices set voided_at = '2026-05-01' where number = 'GOODS-OUT-C' and workspace_id = pg_temp.u(10);
  alter table public.invoices enable trigger user;
end $$;
select is(pg_temp.returned('2026-04-01', '2026-06-30'), 'G 5002, O 3000, S 10000, Z 10001, c G 4000', 'a document voided since is corrected where it was declared');

-- ── the one table of the kinds ──
select is(public.vat_return_untaxed_category('{"vat_category": "AE", "commercial": {"supply": "goods"}}', '', 'ES'), 'domestic_reverse', 'goods without a country of the customer: sold at home');
select is(public.vat_return_untaxed_category('{"vat_category": "AE"}', '', 'ES'), 'AE', 'a service without one stays inside the Union');
select is(public.vat_return_untaxed_category('{"vat_category": "G", "commercial": {"deposit": {"for": "goods"}}}', 'CH', 'ES'), 'Z', 'a deposit is what it is for');
select is(public.vat_return_untaxed_category('{"vat_category": "E"}', 'ES', 'ES'), 'E', 'an exempt sale stays exempt');
select is(public.vat_return_untaxed_category('{}', 'ES', 'ES'), '', 'a line without a category has none');
select ok(not has_function_privilege('authenticated', 'public.vat_return_untaxed_category(jsonb,text,text)', 'execute')
  and not has_function_privilege('authenticated', 'public.vat_return_states_apart(text)', 'execute')
  and not has_function_privilege('authenticated', 'public.vat_return_parts(uuid,date,date)', 'execute'), 'nobody calls them from outside');

select * from finish();
rollback;
