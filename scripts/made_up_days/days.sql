-- SPDX-License-Identifier: AGPL-3.0-or-later
-- ==================================================================================================== the made-up days
-- From a seed, a few hundred steps in any order: sell, invoice, deliver, take payment, credit, order, receive, take a bill, pay, count.
-- Some are sent twice, some are broken off after the server wrote, some before. After each one the books of the business are compared with
-- what the days themselves wrote down, and the checks of the app must report nothing. The same seed gives the same days.
--
-- What the days know: each sale with what it comes to, was paid and credited, and the pieces on the shelf. They enter it only when the
-- server has accepted the step, from the numbers they sent, never from a figure the server answers.
create temp table sale (k text primary key, customer text, supply text, unit int, pieces int, gross int, paid int default 0, credited int default 0, back int default 0, sent int default 0, day date, ordered boolean default false, cancelled boolean default false);
create temp table note (nth serial, k text primary key, sale text, cents int, back int default 0);
create temp table bill (k text primary key, gross int, paid int default 0);
create temp table shelf (pieces int not null);
insert into shelf values (10);
update public.workspaces set feature_flags = feature_flags || '{"stockTakeOut": true}' where id = pg_temp.u(101);
create temp table run (step int, what text, how text, answer text);
create temp table found (step int, what text, difference text);

-- rows the steps wrote so far, for each table of the app: a step that is sent twice adds nothing the second time
create function pg_temp.written() returns jsonb language sql volatile as $f$
  select jsonb_object_agg(c.relname, n) from pg_class c cross join lateral (select pg_stat_get_xact_tuples_inserted(c.oid) + pg_stat_get_xact_tuples_updated(c.oid) + pg_stat_get_xact_tuples_deleted(c.oid)) x(n)
   where c.relnamespace = 'public'::regnamespace and c.relkind = 'r' and n > 0
$f$;

-- how the next steps are sent: once; twice; broken off before the server wrote and sent again; or broken off after it wrote, so that the
-- answer that counts is the second one
create temp table sending (how text not null);
insert into sending values ('once');
create or replace function pg_temp.does(n int, p_key text, p_function text, p_args jsonb, p_field text default null) returns text language plpgsql as $f$
declare v text; w text; h text := (select how from sending); q text; before jsonb; more text;
begin
  q := format('select (public.%I(%s))::text', p_function, (select string_agg(format('%I => %L', key, value), ', ') from jsonb_each_text(p_args)));
  if not p_args ? 'p_request_id' then h := 'once'; end if;
  if h = 'broken off before' then
    begin
      perform pg_temp.says(n, p_function || ' ' || p_key || ' (lost)', q);
      raise exception 'broken off';
    exception when others then if sqlerrm <> 'broken off' then raise; end if;
    end;
  end if;
  v := pg_temp.says(n, p_function || ' ' || p_key, q);
  if h in ('twice', 'broken off after') and v not like 'ERR %' then
    before := pg_temp.written();
    w := pg_temp.says(n, p_function || ' ' || p_key || ' (again)', q);
    select string_agg(format('%s %s', a.key, a.value::int - coalesce((before ->> a.key)::int, 0)), ', ' order by a.key) into more
      from jsonb_each_text(pg_temp.written()) a where a.value::int > coalesce((before ->> a.key)::int, 0);
    if w like 'ERR %' then
      insert into found values ((select count(*) from run), p_function || ' ' || p_key, 'sent again it is refused: ' || w);
    elsif more is not null then
      insert into found values ((select count(*) from run), p_function || ' ' || p_key, 'sent again it writes: ' || more);
    elsif p_field is not null and v like '{%' and w::jsonb #> string_to_array(p_field, '.') is distinct from v::jsonb #> string_to_array(p_field, '.') then
      insert into found values ((select count(*) from run), p_function || ' ' || p_key, format('sent again it answers %s and not %s', w, v));
    end if;
    if h = 'broken off after' then v := w; end if;
  end if;
  if p_field is not null and v like '{%' then v := v::jsonb #>> string_to_array(p_field, '.'); end if;
  insert into known values (p_key, v) on conflict (k) do update set v = excluded.v;
  return v;
end $f$;

create function pg_temp.one_of(variadic p text[]) returns text language sql volatile as $f$ select p[1 + floor(random() * array_length(p, 1))::int] $f$;
create function pg_temp.between(a int, b int) returns int language sql volatile as $f$ select a + floor(random() * (b - a + 1))::int $f$;
create function pg_temp.today() returns date language sql stable as $f$ select public.workspace_today(pg_temp.u(101)) $f$;
-- the lot with the most pieces on the shelf of A, and how many they are
create function pg_temp.fullest(out lot uuid, out pieces int) language sql stable as $f$
  select l.id, q.n::int from public.stock_lots l cross join lateral (select coalesce(sum(case when t.kind = 'warehouse' then m.quantity else 0 end - case when f.kind = 'warehouse' then m.quantity else 0 end), 0)
    from public.stock_movements m join public.stock_locations f on f.id = m.from_location_id join public.stock_locations t on t.id = m.to_location_id where m.lot_id = l.id) q(n)
   where l.workspace_id = pg_temp.u(101) order by 2 desc, l.created_datetime limit 1
$f$;
create function pg_temp.customer(p text) returns text language sql stable as $f$
  select case p when 'Ana' then pg_temp.u(204)::text when 'Ben' then pg_temp.u(205)::text else pg_temp.id(p) end
$f$;
create function pg_temp.cents(p int) returns text language sql immutable as $f$ select trim(to_char(p / 100.0, '999990.00')) $f$;

-- one line of an invoice or an order of A
create function pg_temp.line_of(p_supply text, p_pieces int, p_cents int) returns jsonb language sql volatile as $f$
  select jsonb_build_array(jsonb_strip_nulls(jsonb_build_object('line_id', gen_random_uuid(), 'description', case p_supply when 'goods' then 'Café en grains 250 g' else 'Conseil' end, 'quantity', p_pieces::text,
    'unit_price', pg_temp.cents(p_cents), 'basis', 'gross', 'supply', p_supply, 'item_id', case p_supply when 'goods' then pg_temp.id('coffee A') end, 'base_quantity', '1',
    'unit', '{"code": "piece", "label": "pc"}'::jsonb)))
$f$;

-- the steps: each says what it did, or null when there was nothing to do. Goods are credited before the first delivery or after the last, and not
-- delivered after a credit note: in between the server brings too much back (#5910)
create function pg_temp.sells(i int) returns text language plpgsql as $f$
declare c text := pg_temp.one_of('Ana', 'Ben', 'B at A'); s text := pg_temp.one_of('goods', 'goods', 'general'); p int := pg_temp.between(1, 6); u int; k text := 'S' || i;
begin
  u := case s when 'goods' then 790 else pg_temp.between(500, 9000) end;
  if pg_temp.bills(1, k, pg_temp.customer(c), pg_temp.today(), pg_temp.line_of(s, p, u)) not like 'ERR %' then
    insert into sale (k, customer, supply, unit, pieces, gross, day) values (k, c, s, u, p, p * u, pg_temp.today());
  end if;
  return format('%s invoices %s %s at %s to %s', k, p, s, pg_temp.cents(u), c);
end $f$;
create function pg_temp.delivers(i int) returns text language plpgsql as $f$
declare s sale; f record; n int;
begin
  select * into s from sale where supply = 'goods' and credited = 0 and sent - back + credited / unit < pieces order by random() limit 1;
  select * into f from pg_temp.fullest();
  if s.k is null or f.pieces < 1 then return null; end if;
  n := least(f.pieces, pg_temp.between(1, s.pieces - s.sent + s.back - s.credited / s.unit));
  if pg_temp.does(1, 'D' || i, 'deliver_goods_v1', jsonb_build_object('p_workspace_id', pg_temp.u(101), 'p_source_kind', case when s.ordered then 'order' else 'invoice' end,
      'p_source_id', pg_temp.id(s.k || case when s.ordered then ' order' else '' end), 'p_request_id', pg_temp.req(), 'p_day', pg_temp.today(), 'p_lines', jsonb_build_array(jsonb_build_object('line_id',
        case when s.ordered then pg_temp.order_lines(s.k || ' order') #>> '{0,line_id}' else (select lines #>> '{0,commercial,line_id}' from public.invoices where id::text = pg_temp.id(s.k)) end,
        'quantity', n::text, 'picks', jsonb_build_array(jsonb_build_object('lot_id', f.lot, 'quantity', n::text)))))) not like 'ERR %' then
    update sale set sent = sent + n where k = s.k;
    update shelf set pieces = pieces - n;
  end if;
  return format('%s of %s delivered', n, s.k);
end $f$;
create function pg_temp.is_paid(i int) returns text language plpgsql as $f$
declare s sale; n int; d date;
begin
  select * into s from sale where gross - credited > paid order by random() limit 1;
  if s.k is null then return null; end if;
  n := case when random() < 0.6 then s.gross - s.credited - s.paid else pg_temp.between(1, s.gross - s.credited - s.paid) end;
  d := s.day + pg_temp.between(0, pg_temp.today() - s.day);
  if pg_temp.does(1, 'P' || i, 'take_invoice_payment_v1', jsonb_build_object('p_workspace_id', pg_temp.u(101), 'p_invoice_id', pg_temp.id(s.k), 'p_amount_cents', n,
      'p_method', pg_temp.one_of('bank_transfer', 'cash'), 'p_paid_on', d, 'p_note', '', 'p_request_id', pg_temp.req())) not like 'ERR %' then
    update sale set paid = paid + n where k = s.k;
  end if;
  return format('%s paid on %s for %s', pg_temp.cents(n), d, s.k);
end $f$;
create function pg_temp.credits(i int) returns text language plpgsql as $f$
declare s sale; n int; b int; v record;
begin
  select * into s from sale where credited < gross and (supply <> 'goods' or sent in (0, pieces)) order by random() limit 1;
  if s.k is null then return null; end if;
  n := pg_temp.between(1, s.pieces - s.credited / s.unit);
  select id, lines #>> '{0,commercial,line_id}' as line into v from public.invoices where id::text = pg_temp.id(s.k);
  if pg_temp.does(1, 'C' || i, 'issue_invoice_credit_note_v1', jsonb_build_object('p_workspace_id', pg_temp.u(101), 'p_invoice_id', v.id, 'p_request_id', pg_temp.req(), 'p_lines',
      jsonb_build_array(jsonb_build_object('line_id', v.line, 'quantity', n::text)), 'p_reason', 'Rendu')
      || case s.supply when 'goods' then '{"p_goods": {"to": "origin"}}'::jsonb else '{}'::jsonb end, 'invoice_id') not like 'ERR %' then
    -- of goods that were sent, the pieces that are credited come back; what was not sent yet is credited first
    b := case s.supply when 'goods' then greatest(0, n - (s.pieces - s.credited / s.unit - (s.sent - s.back))) else 0 end;
    update sale set credited = credited + n * unit, back = back + b where k = s.k;
    insert into note (k, sale, cents) values ('C' || i, s.k, n * s.unit);
    update shelf set pieces = pieces + b;
  end if;
  return format('%s of %s credited', n, s.k);
end $f$;
-- an order, which is confirmed and invoiced; its goods leave before, or later from the order
create function pg_temp.orders_come(i int) returns text language plpgsql as $f$
declare c text := pg_temp.one_of('Ana', 'Ben', 'B at A'); p int := pg_temp.between(1, 6); k text := 'S' || i;
begin
  perform pg_temp.orders(k || ' order', pg_temp.customer(c), pg_temp.today(), pg_temp.line_of('goods', p, 790));
  if pg_temp.invoices_order(k, k || ' order', pg_temp.today()) not like 'ERR %' then
    insert into sale (k, customer, supply, unit, pieces, gross, day, ordered) values (k, c, 'goods', 790, p, p * 790, pg_temp.today(), true);
  end if;
  return format('%s: %s ordered %s goods, invoiced', k, c, p);
end $f$;
-- an invoice nobody paid is cancelled, and its goods come back
create function pg_temp.cancels(i int) returns text language plpgsql as $f$
declare s sale;
begin
  select * into s from sale where paid = 0 and credited = 0 and not ordered order by random() limit 1;
  if s.k is null then return null; end if;
  if pg_temp.does(1, 'X' || i, 'request_invoice_void_v1', jsonb_build_object('p_invoice_id', pg_temp.id(s.k), 'p_request_id', pg_temp.req(), 'p_reason', 'Erreur')) not like 'ERR %' then
    update shelf set pieces = pieces + s.sent - s.back;
    delete from sale where k = s.k;
  end if;
  return format('%s cancelled', s.k);
end $f$;
-- a customer who paid more than is left after a credit note gets it back
create function pg_temp.pays_back(i int) returns text language plpgsql as $f$
declare r record; n int;
begin
  -- of several credit notes the last one is paid back first
  select * into r from (select t.k, t.sale, least(t.cents - t.back, s.paid + s.credited - s.gross - coalesce((select sum(x.cents - x.back) from note x where x.sale = t.sale and x.nth > t.nth), 0))::int as over
    from note t join sale s on s.k = t.sale) x where over > 0 order by random() limit 1;
  if r.k is null then return null; end if;
  n := case when random() < 0.6 then r.over else pg_temp.between(1, r.over) end;
  if pg_temp.does(1, 'R' || i, 'request_refund_v1', jsonb_build_object('p_invoice_id', pg_temp.id(r.k), 'p_request_id', pg_temp.req(), 'p_note', 'Remboursement', 'p_amount_cents', n)) not like 'ERR %' then
    update note set back = back + n where k = r.k;
    update sale set paid = paid - n where k = r.sale;
  end if;
  return format('%s paid back on %s of %s', pg_temp.cents(n), r.k, r.sale);
end $f$;
create function pg_temp.buys(i int) returns text language plpgsql as $f$
declare a uuid := pg_temp.u(101); n int := pg_temp.between(5, 30); c int := pg_temp.between(390, 460); k text := 'O' || i; net int; vat int;
begin
  net := n * c; vat := round(net * 0.055);
  perform pg_temp.does(1, k, 'save_purchase_order_v1', jsonb_build_object('p_workspace_id', a, 'p_request_id', pg_temp.req(), 'p_expected_revision', 0, 'p_payload',
    jsonb_build_object('supplier_id', pg_temp.id('roaster'), 'currency', 'EUR', 'lines', jsonb_build_array(jsonb_build_object('description', 'Café en grains 250 g',
      'service_id', pg_temp.id('coffee A'), 'quantity', n, 'unit_price_cents', c)))), 'id');
  perform pg_temp.does(1, k || ' sent', 'mark_purchase_order_sent_v1', jsonb_build_object('p_workspace_id', a, 'p_order_id', pg_temp.id(k), 'p_revision', 1, 'p_request_id', pg_temp.req()));
  perform pg_temp.does(1, k || ' in', 'record_purchase_order_receipt_v1', jsonb_build_object('p_workspace_id', a, 'p_order_id', pg_temp.id(k), 'p_revision', 2, 'p_received_on', pg_temp.today(),
    'p_lines', jsonb_build_array(jsonb_build_object('line_no', 1, 'quantity', n)), 'p_note', '', 'p_request_id', pg_temp.req()), 'receipt_id');
  if pg_temp.does(1, k || ' on the shelf', 'put_away_receipt_v1', jsonb_build_object('p_workspace_id', a, 'p_receipt_id', pg_temp.id(k || ' in'), 'p_request_id', pg_temp.req(), 'p_allocations',
      jsonb_build_array(jsonb_build_object('receipt_line_id', (select id from public.purchase_order_receipt_lines where receipt_id::text = pg_temp.id(k || ' in')),
        'location_id', pg_temp.place(101, 'warehouse'), 'quantity', n::text, 'lot', jsonb_build_object('code', k), 'cost', '{"state": "order_price"}'::jsonb)))) not like 'ERR %' then
    update shelf set pieces = pieces + n;
  end if;
  perform pg_temp.does(1, k || ' bill', 'save_purchase_draft_v1', jsonb_build_object('p_workspace_id', a, 'p_request_id', pg_temp.req(), 'p_expected_revision', 0, 'p_payload',
    jsonb_build_object('kind', 'bill', 'supplier_id', pg_temp.id('roaster'), 'original_reference', k, 'original_date', pg_temp.today(), 'payer_kind', 'unpaid', 'lines',
      jsonb_build_array(jsonb_build_object('description', 'Café en grains 250 g', 'gross_cents', net + vat, 'net_cents', net, 'tax_cents', vat, 'tax_rate_percent', 5.5, 'recoverable_tax_cents', vat)))), 'purchase_id');
  perform pg_temp.does(1, k || ' joined', 'link_purchase_to_order_v1', jsonb_build_object('p_workspace_id', a, 'p_purchase_id', pg_temp.id(k || ' bill'), 'p_order_id', pg_temp.id(k)));
  perform pg_temp.does(1, k || ' handed in', 'submit_purchase_v1', jsonb_build_object('p_workspace_id', a, 'p_purchase_id', pg_temp.id(k || ' bill'), 'p_revision', 1, 'p_request_id', pg_temp.req()), 'state');
  if pg_temp.does(1, k || ' approved', 'decide_purchase_v1', jsonb_build_object('p_workspace_id', a, 'p_purchase_id', pg_temp.id(k || ' bill'), 'p_revision', 1, 'p_approve', true, 'p_reason', '',
      'p_request_id', pg_temp.req()), 'state') = 'approved' then
    insert into bill values (k || ' bill', net + vat);
  end if;
  return format('%s: %s bags at %s bought, billed %s', k, n, pg_temp.cents(c), pg_temp.cents(net + vat));
end $f$;
create function pg_temp.pays_a_bill(i int) returns text language plpgsql as $f$
declare b bill; n int;
begin
  select * into b from bill where paid < gross order by random() limit 1;
  if b.k is null then return null; end if;
  n := case when random() < 0.6 then b.gross - b.paid else pg_temp.between(1, b.gross - b.paid) end;
  if pg_temp.pays(1, b.k, n) not like 'ERR %' then update bill set paid = paid + n where k = b.k; end if;
  return format('%s paid on %s', pg_temp.cents(n), b.k);
end $f$;
-- pieces are thrown away, by hand and without a document
create function pg_temp.loses(i int) returns text language plpgsql as $f$
declare f record; n int;
begin
  select * into f from pg_temp.fullest();
  if f.pieces < 1 then return null; end if;
  n := pg_temp.between(1, least(f.pieces, 3));
  if pg_temp.does(1, 'L' || i, 'stock_move_v1', jsonb_build_object('p_workspace_id', pg_temp.u(101), 'p_request_id', pg_temp.req(), 'p_reason', 'loss', 'p_lines',
      jsonb_build_array(jsonb_build_object('item_id', pg_temp.id('coffee A'), 'lot_id', f.lot, 'quantity', n::text, 'from', pg_temp.place(101, 'warehouse'), 'to', pg_temp.place(101, 'loss'))))) not like 'ERR %' then
    update shelf set pieces = pieces - n;
  end if;
  return format('%s thrown away', n);
end $f$;
create function pg_temp.a_day_passes(i int) returns text language plpgsql as $f$
begin
  perform clock.move((pg_temp.today() + pg_temp.between(1, 2) + time '09:00') at time zone 'Europe/Paris');
  return 'it is ' || pg_temp.today();
end $f$;

-- what the business says against what the days wrote down
create function pg_temp.compared() returns text language plpgsql as $f$
declare v text := ''; r record; v_out bigint;
begin
  select v || coalesce(string_agg(format('%s: %s; ', x ->> 'check', x ->> 'detail'), ''), '') into v
    from jsonb_array_elements(pg_temp.reads(1, format('select jsonb_agg(to_jsonb(x)) from public.reconcile_workspace(%L) x', pg_temp.u(101)))) x;
  for r in select customer, sum(gross - paid - credited) as owes from sale group by 1 loop
    v := v || pg_temp.differs(r.customer, 'owes', r.owes, 'the statement says', pg_temp.on_statement(1, pg_temp.customer(r.customer)::uuid, pg_temp.today()));
  end loop;
  select sum(gross - paid) into v_out from bill;
  v := v || pg_temp.differs('the roaster', 'is owed', v_out, 'the bills say', pg_temp.on_bills(pg_temp.id('roaster')::uuid, pg_temp.today()));
  select (select pieces from shelf) as known, coalesce(sum(q.pieces), 0) as there into r from (select pieces from pg_temp.fullest() where false union all
    select sum(case when t.kind = 'warehouse' then m.quantity else 0 end - case when f.kind = 'warehouse' then m.quantity else 0 end)::int from public.stock_movements m
      join public.stock_locations f on f.id = m.from_location_id join public.stock_locations t on t.id = m.to_location_id where m.workspace_id = pg_temp.u(101)) q;
  if r.known <> r.there then v := v || format('on the shelf %s, by the movements %s; ', r.known, r.there); end if;
  return v;
end $f$;
-- the owner makes an account for each role the books ask for
create function pg_temp.accounts_named() returns void language plpgsql as $f$
declare v_role text; v text; a uuid := pg_temp.u(101);
begin
  for v_role in select d ->> 'subject' from jsonb_array_elements(pg_temp.reads(1, format('select public.compute_postings(%L, %L, %L, %L)', a, pg_temp.site(1), '2027-06-01', pg_temp.today())) -> 'blockers') d
      where d ->> 'block' = 'unmappedRole' order by 1 loop
    v := pg_temp.does(1, 'account ' || v_role, 'save_book_account', jsonb_build_object('p_workspace_id', a, 'p_issuer_site_id', pg_temp.site(1), 'p_id', null, 'p_code', upper(v_role), 'p_name', v_role,
      'p_account_type', public.book_role_account_type(v_role), 'p_is_posting', true, 'p_origin', 'manual', 'p_expected_revision', 0), 'id');
    perform pg_temp.does(1, 'use of ' || v_role, 'save_book_mapping', jsonb_build_object('p_workspace_id', a, 'p_issuer_site_id', pg_temp.site(1), 'p_role', v_role, 'p_account_id', v,
      'p_effective_from', '2027-06-01', 'p_expected_revision', 0));
  end loop;
end $f$;
-- and the books: every posting comes to nothing, and they say what the customers and the suppliers owe
create function pg_temp.books_compared() returns text language plpgsql as $f$
declare v text := ''; r record;
begin
  perform pg_temp.accounts_named();
  create temp table journal_now on commit drop as select * from pg_temp.journal(1, '2027-06-01', pg_temp.today());
  select string_agg(format('the posting of %s %s is out by %s; ', kind, document, pg_temp.eur(s)), '') into r from (select kind, document, sum(cents) as s from journal_now group by 1, 2 having sum(cents) <> 0) x;
  v := v || coalesce(r.string_agg, '');
  select sum(cents) filter (where role = 'customers') as customers, -sum(cents) filter (where role = 'suppliers') as suppliers into r from journal_now;
  v := v || pg_temp.differs('all customers', 'owe', (select sum(gross - paid - credited) from sale), 'the journal says', r.customers)
         || pg_temp.differs('all suppliers', 'are owed', (select sum(gross - paid) from bill), 'the journal says', r.suppliers);
  -- the VAT the books owe and deduct is the one the return says
  for r in select d.direction, x.vat, (select case d.direction when 'output' then -sum(cents) filter (where role = 'vat_output') else sum(cents) filter (where role = 'vat_input') end from journal_now) as booked
      from unnest(array['output', 'input']) d(direction) cross join lateral (select sum((e ->> 'vat_cents')::bigint) as vat from jsonb_array_elements(pg_temp.reads(1,
        format('select coalesce(jsonb_agg(to_jsonb(x)), ''[]'') from public.compute_vat_return(%L, %L, %L) x', pg_temp.u(101), '2027-06-01', pg_temp.today()))) e where e ->> 'direction' = d.direction) x loop
    v := v || pg_temp.differs('VAT, ' || r.direction, 'the return says', r.vat, 'the journal', r.booked);
  end loop;
  drop table journal_now;
  -- what was invoiced is one amount on the overview
  v := v || pg_temp.differs('invoiced', 'by the days', (select sum(gross - credited) from sale), 'the overview', (select (x ->> 'invoiced_minor')::bigint - (x ->> 'credit_notes_minor')::bigint from pg_temp.reads(1, format('select public.kpi_finance_summary(%L, %L, %L)', pg_temp.u(101), '2027-06',
    to_char(pg_temp.today(), 'YYYY-MM'))) x));
  return v;
end $f$;

select setseed(1.0 / (1 + :SEED));
do $do$
declare i int; w text; h text; v text; t timestamptz;
begin
  for i in 1..:STEPS loop
    update sending set how = case when random() < 0.7 then 'once' else pg_temp.one_of('twice', 'broken off before', 'broken off after') end returning how into h;
    t := (select clock.at.t from clock.at);
    w := case when random() < 0.18 then pg_temp.sells(i) when random() < 0.1 then pg_temp.orders_come(i) when random() < 0.06 then pg_temp.cancels(i) when random() < 0.04 then pg_temp.loses(i) when random() < 0.12 then pg_temp.pays_back(i) when random() < 0.25 then pg_temp.delivers(i) when random() < 0.35 then pg_temp.is_paid(i) when random() < 0.3 then pg_temp.credits(i)
      when random() < 0.2 then pg_temp.buys(i) when random() < 0.35 then pg_temp.pays_a_bill(i) else pg_temp.a_day_passes(i) end;
    continue when w is null;
    insert into run values (i, w, h, pg_temp.refused(t));
    v := pg_temp.compared();
    if i % 10 = 0 then v := v || pg_temp.books_compared(); end if;
    if v <> '' then insert into found values (i, w, v); end if;
    exit when (select count(*) from found) > 5;
  end loop;
end $do$;

-- faults put in on purpose at the end of the days, past every guard of the tables: each one must be found, or the comparisons prove nothing
create temp table planted (fault text, difference text);
create function pg_temp.plants(p_fault text, p_sql text) returns void language plpgsql as $f$
declare v text; n int;
begin
  begin
    execute p_sql;
    get diagnostics n = row_count;
    v := pg_temp.compared() || pg_temp.books_compared();
    raise exception 'only tried';
  exception when others then if sqlerrm <> 'only tried' then raise; end if;
  end;
  insert into planted values (p_fault, case when n = 0 then 'NOT PUT IN' else v end);
end $f$;
set constraints all immediate;
set local session_replication_role = replica;
select pg_temp.plants('a payment that settles a cent more than it brought', $q$update public.invoice_match_payments set amount_cents = amount_cents + 1
  where id = (select id from public.invoice_match_payments where workspace_id = pg_temp.u(101) order by id limit 1)$q$);
select pg_temp.plants('a payment whose entry in the account is a cent less', $q$update public.ledger_entries set amount_cents = amount_cents - 1
  where id = (select payment_ledger_id from public.invoice_match_payments where workspace_id = pg_temp.u(101) and amount_cents > 1 order by id limit 1)$q$);
select pg_temp.plants('goods that leave the shelf without a document', $q$insert into public.stock_movements overriding system value
  select (jsonb_populate_record(x, jsonb_build_object('id', gen_random_uuid(), 'request_id', gen_random_uuid(), 'quantity', 1))).* from public.stock_movements x where x.workspace_id = pg_temp.u(101) and x.reason = 'sale' limit 1$q$);
select pg_temp.plants('a bill that is a cent higher', $q$update public.purchase_lines set gross_cents = gross_cents + 1, net_cents = net_cents + 1
  where purchase_id::text = (select pg_temp.id(k) from bill order by k limit 1)$q$);
select pg_temp.plants('an invoice whose tax is ten cents more', $q$update public.invoices set vat_totals = jsonb_set(vat_totals, '{0,vat_cents}', to_jsonb((vat_totals #>> '{0,vat_cents}')::int + 10))
  where id::text = (select pg_temp.id(k) from sale order by k limit 1)$q$);
select pg_temp.plants('a credit note that is gone', $q$delete from public.invoices where id::text = (select pg_temp.id(k) from note where back = 0 order by nth limit 1)$q$);
select pg_temp.plants('an invoice that stands twice', $q$insert into public.invoices overriding system value
  select (jsonb_populate_record(x, jsonb_build_object('id', gen_random_uuid(), 'number', 'INV-TWICE'))).* from public.invoices x where x.id::text = (select pg_temp.id(k) from sale order by k limit 1)$q$);
set local session_replication_role = origin;

\pset format unaligned
\pset tuples_only on
select format('%s %s [%s] %s', step, what, how, answer) from run order by step;
select 'FOUND ' || format('%s %s: %s', step, what, difference) from found order by step;
select case when difference in ('', 'NOT PUT IN') then 'MISSED ' else 'planted ' end || format('%s: %s', fault, left(difference, 200)) from planted;
select format('seed :SEED: %s steps, %s refused, %s differences', count(*), count(*) filter (where answer <> ''), (select count(*) from found)) from run;
rollback;
