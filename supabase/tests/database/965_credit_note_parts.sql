-- SPDX-License-Identifier: AGPL-3.0-or-later
--
-- A credit note is paid back in parts, each on its day and its way, or kept as credit for the next invoice: the amounts,
-- the books, the tax on receipt, the balances, both approvals, a repeated request and a closed period. A credit note
-- names its reason and where its goods go, its preview says its figures and leaves nothing behind, and a write-off gives
-- up what is still due. Two people at once are the race script's: here one session shows the refusals. Rolled back.
begin;
select plan(84);

create or replace function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select format('00000000-0000-4000-8000-%s', lpad(n::text, 12, '0'))::uuid
$f$;
create or replace function pg_temp.today() returns date language sql stable security definer as $f$
  select public.workspace_today(pg_temp.u(101))
$f$;
-- the answer of a statement run as a user, the deferred checks included, or ERR, its code and its detail
create or replace function pg_temp.run_as(n int, p_sql text) returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  execute 'set local role authenticated';
  begin
    execute p_sql into v;
    set constraints all immediate;
    set constraints all deferred;
  exception when others then
    get stacked diagnostics d = pg_exception_detail;
    v := 'ERR ' || sqlstate || coalesce(' ' || nullif(d, ''), '');
  end;
  execute 'reset role';
  return coalesce(v, 'null');
end $f$;
create or replace function pg_temp.loc(p_code text) returns uuid language sql stable as $f$
  select id from public.stock_locations where workspace_id = pg_temp.u(101) and code = p_code
$f$;
create or replace function pg_temp.place(p_kind text) returns uuid language sql stable as $f$
  select id from public.stock_locations where workspace_id = pg_temp.u(101) and kind = p_kind order by created_datetime limit 1
$f$;
-- The reads are volatile on purpose: they must see what a command run earlier in the same statement wrote.
create or replace function pg_temp.on_hand(p_item int) returns text language sql as $f$
  select trim_scale(coalesce(sum(quantity), 0))::text from public.stock_balances
   where item_id = pg_temp.u(p_item) and location_id = pg_temp.loc('MAIN')
$f$;
create or replace function pg_temp.goods(p_item int, p_qty text, p_unit text default 'piece', p_units jsonb default null) returns jsonb language sql as $f$
  select jsonb_strip_nulls(jsonb_build_object('description', 'Goods', 'quantity', p_qty, 'unit_price', '10', 'basis', 'net',
    'supply', 'goods', 'item_id', pg_temp.u(p_item), 'unit', jsonb_build_object('code', p_unit, 'label', p_unit, 'un_ece_code', 'C62'),
    'units', p_units))
$f$;
-- an invoice of one goods line, issued: its id, or what refused it
create or replace function pg_temp.invoice(p_req int, p_item int, p_qty text, p_unit text default 'piece', p_units jsonb default null) returns text language plpgsql as $f$
declare v_draft text; v_out text;
begin
  v_draft := pg_temp.run_as(1, format($q$select public.save_standalone_invoice_draft_v1(%L, null, null, %L, %L, %L, '', '', %L)::text$q$,
    pg_temp.u(101), pg_temp.u(203), pg_temp.today(), pg_temp.today() + 30, jsonb_build_array(pg_temp.goods(p_item, p_qty, p_unit, p_units))));
  if v_draft not like '{%' then return 'draft ' || v_draft; end if;
  v_out := pg_temp.run_as(1, format('select public.issue_standalone_invoice_v1(%L, %L, 1, %L)::text', pg_temp.u(101), v_draft::jsonb ->> 'draft_id', pg_temp.u(p_req)));
  if v_out not like '{%' then return 'issue ' || v_out; end if;
  return v_out::jsonb ->> 'invoice_id';
end $f$;
create or replace function pg_temp.inv(p_key text) returns uuid language sql stable as $f$
  select case when current_setting(p_key, true) ~ '^[0-9a-f-]{36}$' then current_setting(p_key, true)::uuid end
$f$;
-- the first line of an invoice, by its line id
create or replace function pg_temp.line(p_invoice uuid) returns text language sql stable as $f$
  select lines -> 0 #>> '{commercial,line_id}' from public.invoices where id = p_invoice
$f$;
-- a credit note of [p_qty] of the invoice's first line: the answer, or ERR and its code and detail
create or replace function pg_temp.credit(p_req int, p_invoice uuid, p_qty text) returns text language sql as $f$
  select pg_temp.run_as(1, format('select public.issue_invoice_credit_note_v1(%L, %L, %L, %L::jsonb)::text', pg_temp.u(101), p_invoice,
    pg_temp.u(p_req), jsonb_build_array(jsonb_build_object('line_id', pg_temp.line(p_invoice), 'quantity', p_qty))))
$f$;
-- the credit note a credit answered, or null
create or replace function pg_temp.cn(p_answer text) returns uuid language sql stable as $f$
  select case when p_answer like '{%' then (p_answer::jsonb ->> 'invoice_id')::uuid end
$f$;
create or replace function pg_temp.total(p_invoice uuid) returns text language sql as $f$
  select total_cents::text from public.invoices where id = p_invoice
$f$;
-- a return of an invoice's first sale movement by the stock door, back to MAIN
create or replace function pg_temp.back(p_req int, p_invoice uuid, p_qty text) returns text language sql as $f$
  select left(pg_temp.run_as(1, format('select public.stock_return_v1(%L, %L, %L, ''customer'', %L::jsonb)::text', pg_temp.u(101), pg_temp.u(p_req),
    pg_temp.u(p_req + 10000), jsonb_build_array(jsonb_build_object(
      'return_line_id', pg_temp.u(p_req + 20000),
      'source_movement_id', (select m.id from public.stock_movements m where m.invoice_id = p_invoice and m.reason = 'sale' order by m.line_no, m.part limit 1),
      'quantity', p_qty, 'location', pg_temp.loc('MAIN'))))), 9)
$f$;
create or replace function pg_temp.void(p_invoice uuid) returns text language sql as $f$
  select pg_temp.run_as(1, format('select public.void_invoice(%L)::text', p_invoice))
$f$;
create or replace function pg_temp.pieces(p_item int) returns text language sql as $f$
  select count(*) filter (where location_id = pg_temp.loc('MAIN')) || ' at MAIN, '
         || count(*) filter (where location_id = pg_temp.place('customer')) || ' at the customer'
    from public.stock_tagged_units where workspace_id = pg_temp.u(101) and item_id = pg_temp.u(p_item)
$f$;
-- document p_n of customer p_who, p_age days old; a credit note is negative and names what it credits
create or replace function pg_temp.doc(p_n int, p_cents int, p_credits int default null, p_age int default 20, p_who int default 203)
returns void language sql as $f$
  insert into public.invoices (id, workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency, member_name,
                               workspace_name, issuer_name, signature, period, kind, source, service_date, due_on, issued_at,
                               credit_of_invoice_id, vat_totals, site_id)
  select pg_temp.u(p_n), pg_temp.u(101), pg_temp.u(p_who), pg_temp.u(201), 'N-' || p_n, 'Course',
         jsonb_build_array(jsonb_build_object('kind', 'service', 'label', 'Course', 'amount_cents', p_cents, 'vat_percent', 20)), p_cents, 'EUR', 'Payer', 'Parts',
         'Owner', 'sig', null, 'full', 'standalone', pg_temp.today() - p_age, pg_temp.today() + 10, now() - make_interval(days => p_age),
         case when p_credits is not null then pg_temp.u(p_credits) end,
         jsonb_build_array(jsonb_build_object('percent', 20, 'category', 'S', 'gross_cents', p_cents,
           'net_cents', round(p_cents / 1.2), 'vat_cents', p_cents - round(p_cents / 1.2))),
         (select s.id from public.sites s where s.workspace_id = pg_temp.u(101) and s.is_default)
$f$;
-- a payment of p_cents, or the credit p_ledger, matched to document p_n: what the match says, or the refusal
create or replace function pg_temp.paid(p_n int, p_cents int, p_resolution text default 'exact', p_ledger uuid default null) returns text language plpgsql as $f$
declare v_ledger uuid := p_ledger; v text;
begin
  if v_ledger is null then
    insert into public.ledger_entries (workspace_id, member_id, kind, category, amount_cents, description, period, occurred_on)
    select i.workspace_id, i.member_id, 'credit', 'payment', p_cents, 'Transfer', to_char(pg_temp.today(), 'YYYY-MM'), pg_temp.today()
      from public.invoices i where i.id = pg_temp.u(p_n)
    returning id into v_ledger;
  end if;
  v := pg_temp.run_as(1, format('select public.match_invoice(%L, %L, %L, %L)::text', pg_temp.u(p_n), v_ledger, p_resolution, 'note'));
  if v like 'ERR%' then return v; end if;
  return (select m.paid_cents || ' ' || m.resolution from public.invoice_matches m where m.invoice_id = pg_temp.u(p_n));
end
$f$;
-- credit note p_n is paid back under request p_req: applied, waits or replayed, or the refusal
create or replace function pg_temp.back_paid(p_req int, p_n int, p_cents int default null, p_age int default null, p_way text default null) returns text language plpgsql as $f$
declare v text;
begin
  v := pg_temp.run_as(1, format('select public.request_refund_v1(%L, %L, %L, %L, %L, %L)::text', pg_temp.u(p_n), pg_temp.u(p_req), 'back',
                                p_cents, pg_temp.today() - p_age, p_way));
  if v like 'ERR%' then return v; end if;
  return case when (v::jsonb ->> 'pending')::boolean then 'waits' else 'applied' end || case when v::jsonb ? 'replayed' then ' replayed' else '' end;
end
$f$;
-- the parts of credit note p_n, oldest first, and its aggregate
create or replace function pg_temp.parts(p_n int) returns text language sql as $f$
  select coalesce((select string_agg(concat_ws(' ', r.amount_cents, coalesce(r.way, '-'), case when r.status = 'pending' then 'waits' end), ', '
                                     order by r.paid_at, r.amount_cents)
                     from public.credit_note_refunds r where r.invoice_id = pg_temp.u(p_n)), 'none')
         || ' = ' || coalesce((select m.paid_cents || case when m.status = 'pending' then ' waits' else '' end
                                 from public.invoice_matches m where m.invoice_id = pg_temp.u(p_n)), 'no match')
$f$;
-- volatile and never inlined: it sees what an earlier command of the same statement wrote
create or replace function pg_temp.due(p_n int) returns text language plpgsql as $f$
begin
  return public.credit_note_refund_due_cents(pg_temp.u(p_n))::text;
end
$f$;
-- the balance of customer p_who on the statement (what they owe) / in the account (what they are owed)
create or replace function pg_temp.net(p_who int) returns text language sql as $f$
  select coalesce((select sum(s.amount_cents) from public.customer_statement_items(pg_temp.u(101), pg_temp.u(p_who), now() + interval '1 hour') s), 0)
         || ' / ' || (pg_temp.run_as(1, format('select public.member_account(%L)::text', pg_temp.u(p_who)))::jsonb ->> 'net_position_cents')
$f$;
-- what the books say of document p_n beside its sale: days before today, kind and what moves on the customer's account
create or replace function pg_temp.booked(p_n int) returns text language plpgsql as $f$
declare v jsonb;
begin
  -- the whole of it must be readable: a refusal fails the cast
  v := pg_temp.run_as(1, format('select public.compute_postings(%L, %L, %L, %L)::text', pg_temp.u(101),
         (select s.id from public.sites s where s.workspace_id = pg_temp.u(101) and s.is_default), pg_temp.today() - 300, pg_temp.today()))::jsonb;
  return coalesce((select string_agg(concat_ws(' ', pg_temp.today() - (p ->> 'date')::date, p ->> 'kind', x.cents), ', ' order by p ->> 'date', x.cents)
                     from jsonb_array_elements(v -> 'postings') p
                     cross join lateral (select sum((l ->> 'debit_cents')::bigint - (l ->> 'credit_cents')::bigint) as cents
                                           from jsonb_array_elements(p -> 'lines') l where l ->> 'role' = 'customers') x
                    where p ->> 'document_number' = 'N-' || p_n and p ->> 'kind' in ('receipt', 'refund', 'write_off')), 'nothing');
end
$f$;
-- the tax points of document p_n: days before today and gross
create or replace function pg_temp.taxed(p_n int) returns text language plpgsql as $f$
begin
  return (select string_agg((pg_temp.today() - a.tax_point) || ' ' || a.gross_cents, ', ' order by a.tax_point)
    from public.vat_return_amounts(pg_temp.u(101), '1900-01-01', '9999-12-31') a where a.invoice_id = pg_temp.u(p_n));
end
$f$;
-- what the request that waits asks for, and how many entries customer p_who has
create or replace function pg_temp.asked() returns text language plpgsql as $f$
begin
  return (select string_agg(payload ->> 'amount_cents', ' ') from public.events where workspace_id = pg_temp.u(101) and status = 'pending');
end
$f$;
create or replace function pg_temp.entries(p_who int) returns text language plpgsql as $f$
begin
  return (select count(*)::text from public.ledger_entries where member_id = pg_temp.u(p_who));
end
$f$;
-- the second admin decides the one request that waits
create or replace function pg_temp.decide(p_decision text) returns text language sql as $f$
  select coalesce(nullif(pg_temp.run_as(2, format('select public.respond_to_event(%L, %L)::text', e.id, p_decision = 'accept')), ''), 'decided')
    from public.events e where e.workspace_id = pg_temp.u(101) and e.status = 'pending'
$f$;
-- one line of invoice p_invoice credited, p_n pieces, with a reason and a place for the goods
create or replace function pg_temp.credit(p_req int, p_invoice text, p_n text, p_reason text default null, p_goods jsonb default null) returns text language sql as $f$
  select pg_temp.run_as(1, format('select public.issue_invoice_credit_note_v1(%L, %L, %L, %L, %L, %L)::text', pg_temp.u(101), p_invoice, pg_temp.u(p_req),
    (select jsonb_build_array(jsonb_build_object('line_id', i.lines #>> '{0,commercial,line_id}', 'quantity', p_n)) from public.invoices i where i.id = p_invoice::uuid),
    p_reason, p_goods))
$f$;
create or replace function pg_temp.preview(p_invoice text, p_n text, p_goods jsonb default null) returns text language sql as $f$
  select pg_temp.run_as(1, format('select public.preview_invoice_credit_note_v1(%L, %L, %L, %L)::text', pg_temp.u(101), p_invoice,
    (select jsonb_build_array(jsonb_build_object('line_id', i.lines #>> '{0,commercial,line_id}', 'quantity', p_n)) from public.invoices i where i.id = p_invoice::uuid), p_goods))
$f$;
-- everything an issue leaves behind, counted
create or replace function pg_temp.left_behind() returns text language sql as $f$
  select concat_ws(' ', (select count(*) from public.invoices where workspace_id = pg_temp.u(101)),
    (select count(*) from public.stock_movements where workspace_id = pg_temp.u(101)),
    (select count(*) from public.financial_command_receipts where workspace_id = pg_temp.u(101)),
    (select count(*) from public.events where workspace_id = pg_temp.u(101)),
    (select md5(string_agg(s::text, '|' order by s::text)) from public.number_sequences s where s.workspace_id = pg_temp.u(101)))
$f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'credit' || n || '@example.test', '', now(), now(), now() from generate_series(1, 4) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address)
values (pg_temp.u(101), 'Credit notes', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
        '{"invoicing": true, "standaloneInvoicing": true, "services": true, "stockManagement": true, "stockLots": true, "stockTags": true, "stockReturns": true, "numberSequences": true, "invoiceCreditNotes": true, "moneyTab": true, "accountingBook": true, "bankImport": true}',
        '{"admin": ["manageStock", "viewFinances", "issueInvoices"]}',
        'vat_registered', 'FR40303265045', '30326504500014', '4 avenue de Castelnau', 'Pézenas', '34120',
        '4 avenue de Castelnau, 34120 Pézenas');
-- its first invoice waits for no answer about VAT
update public.workspaces set vat_regime_confirmed_at = now()
 where id = pg_temp.u(101);
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
values (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
       (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, true, 'active', '2026-01-01'),
       (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, false, 'active', '2026-01-01'),
       (pg_temp.u(204), pg_temp.u(101), pg_temp.u(4), false, false, 'active', '2026-01-01');
update public.profiles set display_name = 'Ana Martin', company = 'Martin SAS', street = '1 rue X',
       postal_code = '75001', city = 'Paris', country_code = 'FR', legal_id = '12345678900012'
 where id = pg_temp.u(3);
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, active, valid_from)
values (pg_temp.u(301), pg_temp.u(101), 'Normal 20 %', 20, 'S', true, true, '2000-01-01');
insert into public.services (id, workspace_id, name, price_cents, active, inventory_unit, tracking, stockable, tag_mode, vat_rate_id) values
  (pg_temp.u(401), pg_temp.u(101), 'Mugs', 1000, true, 'piece', 'none', true, 'none', null),
  (pg_temp.u(402), pg_temp.u(101), 'Cups', 1000, true, 'piece', 'none', true, 'none', null),
  (pg_temp.u(403), pg_temp.u(101), 'Plates', 1000, true, 'piece', 'none', true, 'none', null),
  (pg_temp.u(404), pg_temp.u(101), 'Bowls', 1000, true, 'piece', 'none', true, 'none', null),
  (pg_temp.u(405), pg_temp.u(101), 'Glasses', 1000, true, 'piece', 'none', true, 'none', null),
  (pg_temp.u(406), pg_temp.u(101), 'Baskets', 4000, true, 'piece', 'serial', true, 'per_unit', null);
insert into public.item_units (workspace_id, item_id, unit, factor_num, factor_den) values (pg_temp.u(101), pg_temp.u(405), 'box', 6, 1);

-- ── the stock: ten of each, three named baskets ──
select ok(pg_temp.run_as(1, format('select public.stock_move_v1(%L, %L, %L::jsonb, ''receipt'')::text', pg_temp.u(101), pg_temp.u(901), jsonb_build_array(
  jsonb_build_object('item_id', pg_temp.u(401), 'quantity', '10', 'from', pg_temp.place('supplier'), 'to', pg_temp.loc('MAIN')),
  jsonb_build_object('item_id', pg_temp.u(402), 'quantity', '10', 'from', pg_temp.place('supplier'), 'to', pg_temp.loc('MAIN')),
  jsonb_build_object('item_id', pg_temp.u(403), 'quantity', '10', 'from', pg_temp.place('supplier'), 'to', pg_temp.loc('MAIN')),
  jsonb_build_object('item_id', pg_temp.u(404), 'quantity', '10', 'from', pg_temp.place('supplier'), 'to', pg_temp.loc('MAIN')),
  jsonb_build_object('item_id', pg_temp.u(405), 'quantity', '10', 'from', pg_temp.place('supplier'), 'to', pg_temp.loc('MAIN')),
  jsonb_build_object('item_id', pg_temp.u(406), 'quantity', '3', 'from', pg_temp.place('supplier'), 'to', pg_temp.loc('MAIN'),
                     'units', jsonb_build_array(jsonb_build_object('tag', 'E28068940000401561D6B001'), jsonb_build_object('tag', 'E28068940000401561D6B002'),
                                                jsonb_build_object('tag', 'E28068940000401561D6B003')),
                     'new_lot', jsonb_build_object('code', 'BASKETS', 'total_cost_minor', 9000))))) like '{%',
  'fixture: the goods are received at MAIN');
insert into public.sites (id, workspace_id, name, legal_id, country_code, is_default)
select pg_temp.u(601), pg_temp.u(101), 'House', '111', 'FR', true where not exists (select 1 from public.sites s where s.workspace_id = pg_temp.u(101) and s.is_default);
do $$ declare r text; begin
  for r in select unnest(array['customers asset', 'bank asset', 'revenue income', 'vat_output liability', 'vat_pending liability', 'write_off expense']) loop
    if pg_temp.run_as(1, format($q$select public.save_book_mapping(%1$L, s.id, %2$L, (public.save_book_account(%1$L, s.id, null, %2$L, %2$L, %3$L, true, 'manual', 0) ->> 'id')::uuid, '2020-01-01', 0)::text
         from public.sites s where s.workspace_id = %1$L and s.is_default$q$, pg_temp.u(101), split_part(r, ' ', 1), split_part(r, ' ', 2))) like 'ERR%' then
      raise exception 'fixture: no account for %', r;
    end if;
  end loop;
end $$;
update public.workspaces set invoice_legal = '{"vat_tax_point": "cash"}' where id = pg_temp.u(101);

delete from public.validation_policies where workspace_id = pg_temp.u(101);
-- ── W: the write-off of an invoice with a credit note ──
do $$ begin perform pg_temp.doc(301, 373680); perform pg_temp.doc(302, -17760, 301, 15); perform pg_temp.paid(301, 200000, 'under_accepted'); end $$;
select is(regexp_replace(pg_temp.run_as(1, format('select public.request_invoice_writeoff(%L, %L)::text', pg_temp.u(301), 'lost')), '^[0-9a-f-]{36}$', 'asked'), 'asked', 'the rest of an invoice is given up');
select is((select payload ->> 'amount_cents' from public.events where workspace_id = pg_temp.u(101) and type = 'invoice_writeoff'),
          '155920', 'a write-off asks for what is still due');
select is(coalesce(pg_temp.decide('accept'), '') || ', ' || pg_temp.booked(301),
          'decided, 0 receipt -200000, 0 write_off -155920', 'and the books give up the same amount');
select is((select writeoff_cents from public.invoice_matches where invoice_id = pg_temp.u(301)), 155920::bigint, 'which the match keeps');
-- a write-off from before the amount was kept stays as it was booked
update public.invoice_matches set writeoff_cents = null where invoice_id = pg_temp.u(301);
select is(pg_temp.booked(301),
          '0 receipt -200000, 0 write_off -173680', 'a write-off made before stays as it was booked');
-- ── P: parts, their days, the books and the tax ──
do $$ begin perform pg_temp.doc(310, 10000); perform pg_temp.doc(311, -6000, 310, 15); end $$;
select is(pg_temp.back_paid(1001, 311),
          'ERR DKI11', 'an unpaid invoice: nothing is paid back');
select is(pg_temp.paid(310, 7000, 'under_accepted') || ', ' || pg_temp.due(311),
          'ERR DK409, 0', 'fixture: more than what is due is no part');
select is(pg_temp.paid(310, 3000, 'under_accepted') || ', ' || pg_temp.due(311) || ', ' || pg_temp.back_paid(1002, 311),
          '3000 under_accepted, 0, ERR DKI11', 'partly paid: nothing either');
do $$ begin perform pg_temp.doc(320, 10000, null, 40); perform pg_temp.paid(320, 10000); perform pg_temp.doc(321, -6000, 320, 30); end $$;
select is(array[pg_temp.back_paid(1010, 321, 0), pg_temp.back_paid(1011, 321, -5), pg_temp.back_paid(1012, 321, 6001), pg_temp.back_paid(1013, 321, 100, null, 'gold'),
                pg_temp.back_paid(1014, 321, 100, -1), pg_temp.back_paid(1015, 321, 100, 31), pg_temp.parts(321)],
          array['ERR DKB02 refund_amount', 'ERR DKB02 refund_amount', 'ERR DK409', 'ERR DKB02 refund_way', 'ERR DKB02 refund_day_future', 'ERR DKB02 refund_day_before',
                'none = no match'], 'zero, less, more than due, an unknown way, a day to come and a day before the credit note are refused');
select is(pg_temp.back_paid(1020, 321, 2000, 25, 'cash') || ', ' || pg_temp.parts(321) || ', ' || pg_temp.due(321),
          'applied, 2000 cash = 2000, 4000', 'a part is paid back, the rest stays due');
select is(pg_temp.back_paid(1020, 321, 2000, 25, 'cash') || ', ' || pg_temp.parts(321),
          'applied replayed, 2000 cash = 2000', 'the same request again pays nothing more');
select ok(pg_temp.back_paid(1020, 321, 1000, 25, 'cash') like 'ERR%', 'another amount under that request is refused');
select set_config('t.taxed', pg_temp.taxed(321), true);
select is(pg_temp.back_paid(1021, 321, 1500, 10, 'transfer') || ', ' || pg_temp.booked(321),
          'applied, 25 refund 2000, 10 refund 1500', 'each part is booked on its own day');
select is(current_setting('t.taxed') || ' | ' || pg_temp.taxed(321),
          '25 -2000 | 25 -2000, 10 -1500', 'a second part leaves the tax of the first where it was');
select is(pg_temp.back_paid(1022, 321) || ', ' || pg_temp.parts(321) || ', ' || pg_temp.due(321),
          'applied, 2000 cash, 1500 transfer, 2500 - = 6000, 0', 'without an amount the rest is paid back, today');
select is(pg_temp.back_paid(1023, 321) || ', ' || pg_temp.back_paid(1024, 321, 100),
          'ERR DKI06, ERR DKI06', 'then nothing is left to pay back');
select is((select count(*)::text || ' ' || sum(amount_cents) from public.ledger_entries where member_id = pg_temp.u(203) and category = 'refund'), '3 6000', 'three payments out, the total once');
select is((select count(*) from public.invoice_matches where invoice_id = pg_temp.u(321) and credit_ledger_id is null), 1::bigint, 'the aggregate names no single payment out');
-- a payout from before has one row at its very moment: the books are the same with it and without it
do $$ begin perform pg_temp.doc(330, 5000, null, 60); perform pg_temp.paid(330, 5000); perform pg_temp.doc(331, -5000, 330, 50);
  insert into public.invoice_matches (workspace_id, invoice_id, paid_cents, resolution, matched_at) values (pg_temp.u(101), pg_temp.u(331), 5000, 'refunded', now() - interval '45 days'); end $$;
select set_config('t.before', pg_temp.booked(331) || ' ' || pg_temp.taxed(331), true);
insert into public.credit_note_refunds (workspace_id, invoice_id, member_id, amount_cents, paid_at)
select m.workspace_id, m.invoice_id, pg_temp.u(203), m.paid_cents, m.matched_at from public.invoice_matches m where m.invoice_id = pg_temp.u(331);
select is(current_setting('t.before') || ' | ' || pg_temp.booked(331) || ' ' || pg_temp.taxed(331),
          '45 refund 5000 45 -5000 | 45 refund 5000 45 -5000', 'a payout made before is booked and taxed as it was');
-- ── N: two credit notes, a cancelled one ──
do $$ begin perform pg_temp.doc(340, 10000, null, 40); perform pg_temp.paid(340, 8000, 'under_accepted'); perform pg_temp.doc(341, -3000, 340, 30); perform pg_temp.doc(342, -1500, 340, 29);
  perform pg_temp.doc(343, -1000, 340, 28); update public.invoices set voided_at = now() where id = pg_temp.u(343); end $$;
select is(pg_temp.due(341) || ' ' || pg_temp.due(342) || ', ' || pg_temp.back_paid(1030, 342, 700) || ', ' || pg_temp.due(341) || ' ' || pg_temp.due(342),
          '1000 1500, applied, 1000 800', 'a part of one credit note leaves the other as it was');
select is(pg_temp.back_paid(1031, 341, 1001) || ', ' || pg_temp.back_paid(1032, 341, 1000) || ', ' || pg_temp.back_paid(1033, 343),
          'ERR DK409, applied, ERR DKI03', 'neither pays more than its own, a cancelled one nothing');
-- ── K: kept as credit ──
do $$ begin perform pg_temp.doc(350, 10000, null, 40, 204); perform pg_temp.paid(350, 10000); perform pg_temp.doc(351, -6000, 350, 30, 204); end $$;
select set_config('t.net', pg_temp.net(204), true);
select is(current_setting('t.net') || ', ' || pg_temp.back_paid(1040, 351, 4000, null, 'credit') || ', ' || pg_temp.net(204) || ', ' || pg_temp.parts(351),
          '-6000 / 6000, applied, -6000 / 6000, 4000 credit = 4000', 'kept as credit: the customer is owed the same');
select is(pg_temp.back_paid(1040, 351, 4000, null, 'credit') || ', ' || pg_temp.net(204),
          'applied replayed, -6000 / 6000', 'kept once for one request');
select is((select string_agg(kind || ' ' || category || ' ' || amount_cents || ' ' || allocation_mode, ', ') from public.ledger_entries where member_id = pg_temp.u(204) and category <> 'payment'),
          'credit adjustment 4000 explicit', 'one credit and no payment out');
select is((pg_temp.run_as(1, format('select public.workspace_recorded_payments_v1(%L, %L, %L)::text', pg_temp.u(101), pg_temp.today() - 1, pg_temp.today() + 1)) not like 'ERR%')::text || ' '
          || (pg_temp.run_as(1, format('select public.workspace_recorded_payments_v1(%L, %L, %L)::text', pg_temp.u(101), pg_temp.today() - 1, pg_temp.today() + 1))
              like '%' || (select ledger_id from public.credit_note_refunds where invoice_id = pg_temp.u(351)) || '%')::text, 'true false', 'it is no recorded payment');
select is(pg_temp.booked(351) || ' | ' || pg_temp.taxed(351),
          'nothing | 0 -4000', 'the bank books nothing, the tax counts it as settled that day');
do $$ begin perform pg_temp.doc(352, 9000, null, 5, 204); end $$;
select is(pg_temp.paid(352, 0, 'under_accepted', (select ledger_id from public.credit_note_refunds where invoice_id = pg_temp.u(351))) || ', ' || pg_temp.paid(352, 5000) || ', ' || pg_temp.booked(352) || ', ' || pg_temp.net(204),
          '4000 under_accepted, 9000 exact, 0 receipt -5000, -2000 / 2000', 'the credit pays the next invoice, and only the money that came is booked as received');
select is(pg_temp.back_paid(1041, 351, null, null, 'cash') || ', ' || pg_temp.booked(351) || ', ' || pg_temp.net(204),
          'applied, 0 refund 2000, 0 / 0', 'the rest is paid out');
select is((select count(*) from public.reconcile_workspace(pg_temp.u(101))), 0::bigint, 'the ledger and the matches agree') from (select set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(1), 'role', 'authenticated')::text, true)) x;
-- ── A: approvals ──
insert into public.validation_policies (workspace_id, event_type, required_count) values (pg_temp.u(101), 'invoice_payment', 1);
do $$ begin perform pg_temp.doc(360, 10000, null, 40, 204);
  insert into public.invoice_matches (workspace_id, invoice_id, paid_cents, resolution) values (pg_temp.u(101), pg_temp.u(360), 10000, 'exact');
  perform pg_temp.doc(361, -6000, 360, 30, 204); end $$;
select is(pg_temp.back_paid(1050, 361, 2000, 3, 'cash') || ', ' || pg_temp.parts(361) || ', ' || pg_temp.back_paid(1051, 361, 100),
          'applied, 2000 cash waits = 2000 waits, ERR DKI06', 'a first part waits, and another is refused meanwhile');
select is(pg_temp.booked(361) || ', ' || pg_temp.decide('reject') || ', ' || pg_temp.parts(361) || ', ' || pg_temp.entries(204),
          'nothing, decided, none = no match, 4', 'refused, it goes and no payment out was written');
select is(pg_temp.back_paid(1052, 361, 2000, 3, 'cash') || ', ' || pg_temp.decide('accept') || ', ' || pg_temp.parts(361) || ', ' || pg_temp.booked(361),
          'applied, decided, 2000 cash = 2000, 3 refund 2000', 'approved, it is booked on its day');
select is(pg_temp.back_paid(1053, 361, 1000, null, 'card') || ', ' || pg_temp.parts(361) || ', ' || pg_temp.back_paid(1054, 361, 100) || ', ' || pg_temp.decide('reject') || ', ' || pg_temp.parts(361),
          'applied, 2000 cash, 1000 card waits = 2000, ERR DKI06, decided, 2000 cash = 2000', 'a further part waits as its row alone, and goes when it is refused');
select is(pg_temp.net(204) || ', ' || pg_temp.back_paid(1055, 361, 1500, null, 'credit') || ', ' || pg_temp.net(204) || ', ' || pg_temp.decide('accept') || ', ' || pg_temp.net(204) || ', ' || pg_temp.parts(361),
          '-4000 / 4000, applied, -4000 / 4000, decided, -4000 / 4000, 2000 cash, 1500 credit = 3500', 'a part kept as credit changes no balance, waiting or approved');
delete from public.validation_policies where workspace_id = pg_temp.u(101);
insert into public.validation_policies (workspace_id, event_type, required_count) values (pg_temp.u(101), 'refund', 1);
select is(pg_temp.back_paid(1060, 361, 700, 2, 'transfer') || ', ' || pg_temp.parts(361) || ', ' || pg_temp.back_paid(1061, 361, 100) || ', ' || pg_temp.back_paid(1060, 361, 700, 2, 'transfer'),
          'waits, 2000 cash, 1500 credit = 3500, ERR DKI06, waits replayed', 'the rule for payouts: asked once, nothing paid yet');
select is(pg_temp.decide('accept') || ', ' || pg_temp.parts(361) || ', ' || pg_temp.booked(361),
          'decided, 2000 cash, 700 transfer, 1500 credit = 4200, 3 refund 2000, 2 refund 700', 'approved: that part, that day, that way');
select is(pg_temp.back_paid(1062, 361) || ', ' || pg_temp.decide('accept') || ', ' || pg_temp.parts(361),
          'waits, decided, 2000 cash, 700 transfer, 1500 credit, 1800 - = 6000', 'without an amount the approval pays the rest');
delete from public.validation_policies where workspace_id = pg_temp.u(101);
-- ── L: the limit of the rule counts all parts of a credit note ──
insert into public.validation_policies (workspace_id, event_type, required_count, min_amount_cents) values (pg_temp.u(101), 'refund', 1, 10000);
do $$ begin perform pg_temp.doc(380, 373680, null, 40, 204); perform pg_temp.paid(380, 373680); perform pg_temp.doc(381, -17760, 380, 30, 204); perform pg_temp.doc(382, -17760, 380, 29, 204); end $$;
select is(pg_temp.back_paid(1080, 381, 6000) || ', ' || pg_temp.back_paid(1081, 381, 6000) || ', ' || pg_temp.asked() || ', ' || pg_temp.parts(381),
          'applied, waits, 6000, 6000 - = 6000', '60.00 needs nobody, the next 60.00 needs a second person, who reads 60.00');
select is(pg_temp.back_paid(1082, 382, 6000, null, 'credit') || ', ' || pg_temp.back_paid(1083, 382, 6000, null, 'credit') || ', ' || pg_temp.parts(382),
          'applied, waits, 6000 credit = 6000', 'the same for parts kept as credit');
create or replace function pg_temp.direct(p_n int, p_cents int default null) returns text language sql as $f$
  select coalesce(nullif(pg_temp.run_as(1, format('select public.settle_credit_invoice(%L, %L, %L)::text', pg_temp.u(p_n), 'back', p_cents)), ''), 'paid') $f$;
select set_config('t.e', pg_temp.entries(204), true);
select is(pg_temp.direct(381, 100) || ', ' || pg_temp.parts(381),
          'ERR DKI06, 6000 - = 6000', 'a payout at once is refused while a request waits');
update public.events set status = 'rejected' where workspace_id = pg_temp.u(101) and status = 'pending';
select is(pg_temp.direct(381) || ', ' || pg_temp.parts(381) || ', ' || pg_temp.entries(204), 'ERR DKI01 approval_required, 6000 - = 6000, ' || current_setting('t.e'), 'and where the rule asks for a second person: no money is booked');
select is((select count(*) from public.events where workspace_id = pg_temp.u(101) and status = 'pending'), 0::bigint, 'nor is anything left waiting');
select is(pg_temp.direct(381, 3999) || ', ' || pg_temp.parts(381),
          'paid, 3999 -, 6000 - = 9999', 'below the limit it pays');
delete from public.validation_policies where workspace_id = pg_temp.u(101);
insert into public.validation_policies (workspace_id, event_type, required_count) values (pg_temp.u(101), 'invoice_payment', 1);
do $$ begin perform pg_temp.doc(390, 10000, null, 40, 204);
  insert into public.invoice_matches (workspace_id, invoice_id, paid_cents, resolution) values (pg_temp.u(101), pg_temp.u(390), 10000, 'exact');
  perform pg_temp.doc(391, -6000, 390, 30, 204); end $$;
-- a part asked for, then its request ended: what waits, the balances meanwhile, the status, the parts and the entries after
create or replace function pg_temp.ended(p_req int, p_how text, p_way text) returns text language plpgsql as $f$
declare v_entries text := pg_temp.entries(204); v_due text := pg_temp.due(391); v_net text; v_was text := pg_temp.net(204); v_out text; v_event uuid;
begin
  v_out := pg_temp.back_paid(p_req, 391, 2000, null, p_way);
  select id into v_event from public.events where workspace_id = pg_temp.u(101) and status = 'pending';
  if pg_temp.entries(204) <> v_entries then v_out := v_out || ' BOOKED'; end if;
  v_net := split_part(pg_temp.net(204), ' / ', 1);
  if v_net <> split_part(v_was, ' / ', 1) then v_out := v_out || ' STATEMENT ' || v_was || ' > ' || v_net; end if;
  if p_how = 'rejected' then perform pg_temp.decide('reject');
  elsif p_how = 'expired' then
    update public.events set created_at = now() - interval '8 days' where id = v_event;
    perform public.sweep_pending_events(pg_temp.u(101));
  else update public.events set status = p_how, decided_at = now() where id = v_event; end if;
  return v_out || ' ' || (select status from public.events where id = v_event) || ' ' || pg_temp.parts(391)
    || case when pg_temp.due(391) = v_due and pg_temp.entries(204) = v_entries and pg_temp.net(204) = v_was then ' as before' else ' CHANGED' end;
end $f$;
select is(pg_temp.ended(1090, 'rejected', 'cash'),
          'applied rejected none = no match as before', 'a first part in cash, rejected: nothing is left of it');
select is(pg_temp.ended(1091, 'withdrawn', 'cash'),
          'applied withdrawn none = no match as before', 'a first part in cash, withdrawn: nothing is left of it');
select is(pg_temp.ended(1092, 'expired', 'cash'),
          'applied expired none = no match as before', 'a first part in cash, expired: nothing is left of it');
select is(pg_temp.ended(1093, 'rejected', 'credit'),
          'applied rejected none = no match as before', 'a first part kept as credit, rejected: nothing is left of it');
select is(pg_temp.ended(1094, 'withdrawn', 'credit'),
          'applied withdrawn none = no match as before', 'a first part kept as credit, withdrawn: nothing is left of it');
select is(pg_temp.ended(1095, 'expired', 'credit'),
          'applied expired none = no match as before', 'a first part kept as credit, expired: nothing is left of it');
select is(pg_temp.back_paid(1097, 391, 2500) || ', ' || pg_temp.decide('accept') || ', ' || pg_temp.parts(391),
          'applied, decided, 2500 - = 2500', 'then it is paid back');
select is((select l.category || ' ' || l.amount_cents from public.ledger_entries l join public.invoice_matches x on x.credit_ledger_id = l.id where x.invoice_id = pg_temp.u(391)),
          'refund 2500', 'and its entry is written with the approval');
select is(pg_temp.ended(1100, 'rejected', 'cash'),
          'applied rejected 2500 - = 2500 as before', 'a further part in cash, rejected: nothing is left of it');
select is(pg_temp.ended(1101, 'withdrawn', 'cash'),
          'applied withdrawn 2500 - = 2500 as before', 'a further part in cash, withdrawn: nothing is left of it');
select is(pg_temp.ended(1102, 'expired', 'cash'),
          'applied expired 2500 - = 2500 as before', 'a further part in cash, expired: nothing is left of it');
select is(pg_temp.ended(1103, 'rejected', 'credit'),
          'applied rejected 2500 - = 2500 as before', 'a further part kept as credit, rejected: nothing is left of it');
select is(pg_temp.ended(1104, 'withdrawn', 'credit'),
          'applied withdrawn 2500 - = 2500 as before', 'a further part kept as credit, withdrawn: nothing is left of it');
select is(pg_temp.ended(1105, 'expired', 'credit'),
          'applied expired 2500 - = 2500 as before', 'a further part kept as credit, expired: nothing is left of it');
select is(pg_temp.back_paid(1120, 391, 2500) || ', ' || pg_temp.back_paid(1121, 391, 2500) || ', ' || pg_temp.decide('accept') || ', ' || pg_temp.back_paid(1122, 391, 2500) || ', ' || pg_temp.parts(391) || ', ' || pg_temp.due(391),
          'applied, ERR DKI06, decided, ERR DK409, 2500 -, 2500 - = 5000, 1000', 'two parts asked for together are never more than what is due');
delete from public.validation_policies where workspace_id = pg_temp.u(101);
-- ── G: the reason, the goods and the preview ──
insert into public.stock_locations (id, workspace_id, kind, code, name)
select pg_temp.u(501), l.workspace_id, l.kind, 'SHELF', 'Shelf' from public.stock_locations l where l.id = pg_temp.loc('MAIN');
select set_config('t.g', pg_temp.invoice(2001, 401, '5'), true);
select is(pg_temp.on_hand(401) || ', ' || left(pg_temp.credit(2002, current_setting('t.g'), '2', 'damaged', '{"to": "customer"}'), 1) || ', ' || pg_temp.on_hand(401) || ', ' || left(pg_temp.credit(2003, current_setting('t.g'), '1'), 1) || ', ' || pg_temp.on_hand(401),
          '5, {, 5, {, 6', 'two kept by the customer stay away, the one credited next comes back alone');
select is((select string_agg(concat_ws(' ', i.total_cents, coalesce(i.parties ->> 'correction_reason', '-'), coalesce(i.credit_goods ->> 'to', '-'), pg_temp.run_as(1, format('select public.verify_invoice_signature(%L)', i.id))), ', ' order by i.total_cents)
             from public.invoices i where i.credit_of_invoice_id = current_setting('t.g')::uuid),
          '-2400 damaged customer verified, -1200 - - verified', 'the reason and the goods are kept, and the signature covers the reason');
select is(left(pg_temp.credit(2002, current_setting('t.g'), '2', 'damaged', '{"to": "customer"}'), 1) || ', ' || pg_temp.on_hand(401), '{, 6', 'the same request again moves nothing');
select is((select count(*) from public.invoices where credit_of_invoice_id = current_setting('t.g')::uuid), 2::bigint, 'and issues nothing');
select ok(pg_temp.credit(2002, current_setting('t.g'), '2', 'wrong_item', '{"to": "customer"}') like 'ERR%', 'another reason under that request is refused');
select is(array[pg_temp.credit(2010, current_setting('t.g'), '1', null, jsonb_build_object('to', 'place', 'location_id', pg_temp.place('supplier'))),
                pg_temp.credit(2011, current_setting('t.g'), '1', null, jsonb_build_object('to', 'place', 'location_id', pg_temp.u(999))),
                pg_temp.credit(2012, current_setting('t.g'), '1', null, '{"to": "place"}'), pg_temp.credit(2013, current_setting('t.g'), '1', null, '{"to": "moon"}'),
                pg_temp.credit(2014, current_setting('t.g'), '1', repeat('x', 301))],
          array['ERR DKI01 goods_place', 'ERR DKI01 goods_place', 'ERR DKI01 goods_place', 'ERR DKI01 goods', 'ERR DKI01 reason_too_long'],
          'a place without goods, an unknown one, none, an unknown choice and too long a reason are refused');
select is(left(pg_temp.credit(2020, current_setting('t.g'), '1', ' The colour ', jsonb_build_object('to', 'place', 'location_id', pg_temp.u(501))), 1) || ', ' || pg_temp.on_hand(401),
          '{, 6', 'goods sent to another place do not come back where they came from');
select is((select trim_scale(sum(quantity))::text from public.stock_balances where location_id = pg_temp.u(501) and item_id = pg_temp.u(401)), '1', 'but to the place that was chosen');
select set_config('t.h', pg_temp.invoice(2030, 402, '4'), true);
do $$ declare v uuid; begin
  insert into public.ledger_entries (workspace_id, member_id, kind, category, amount_cents, description, period)
  values (pg_temp.u(101), pg_temp.u(203), 'credit', 'payment', 4000, 'T', '2026-01') returning id into v;
  perform pg_temp.run_as(1, format('select public.match_invoice(%L, %L, %L, %L)::text', current_setting('t.h'), v, 'under_accepted', 'n'));
end $$;
select set_config('t.left', pg_temp.left_behind(), true);
select set_config('t.preview', pg_temp.preview(current_setting('t.h'), '2'), true);
select is(current_setting('t.preview')::jsonb - 'goods_places', '{"net_cents": 2000, "vat_cents": 400, "total_cents": 2400, "currency": "EUR", "still_due_cents": 0, "refund_due_cents": 1600, "has_goods": true}'::jsonb,
          'the preview says what the credit note will be, what is still due and what is to be paid back');
select is(pg_temp.left_behind() || ', ' || pg_temp.on_hand(402), current_setting('t.left') || ', 6', 'and leaves nothing behind');
select ok(pg_temp.preview(current_setting('t.h'), '9') like 'ERR DKI01%' and pg_temp.run_as(3, format('select public.preview_invoice_credit_note_v1(%L, %L, %L)::text', pg_temp.u(101), current_setting('t.h'), '[]')) like 'ERR%',
          'it refuses what the credit note refuses, and who may not issue');
do $$ begin perform set_config('t.c', pg_temp.credit(2031, current_setting('t.h'), '2')::jsonb ->> 'invoice_id', true); end $$;
select is((select concat_ws(' ', -c.total_cents, public.invoice_still_due_cents(current_setting('t.h')::uuid), public.credit_note_refund_due_cents(c.id))
             from public.invoices c where c.id = current_setting('t.c')::uuid), '2400 0 1600', 'the credit note issued says the same');
-- ── C: a closed period, and who reads the parts ──
do $$ begin perform pg_temp.doc(370, 10000, null, 140); perform pg_temp.paid(370, 10000); perform pg_temp.doc(371, -6000, 370, 130); perform pg_temp.back_paid(1070, 371, 1000, 120); end $$;
select set_config('t.closed', pg_temp.booked(371), true);
insert into public.book_periods (workspace_id, period_from, period_to, reason) values (pg_temp.u(101), pg_temp.today() - 125, pg_temp.today() - 110, 'owner');
select is(left(pg_temp.back_paid(1071, 371, 500, 115), 9) || ', ' || pg_temp.back_paid(1072, 371, 500, 100) || ', ' || current_setting('t.closed') || ' | ' || pg_temp.booked(371),
          'ERR DKB08, applied, 120 refund 1000 | 120 refund 1000, 100 refund 500', 'a day in a closed period is refused, and a later part changes nothing in it');
select is(array[pg_temp.run_as(3, 'select count(*)::text from public.credit_note_refunds'), pg_temp.run_as(4, 'select count(*)::text from public.credit_note_refunds'),
                pg_temp.run_as(1, 'select count(*)::text from public.credit_note_refunds'), left(pg_temp.run_as(1, 'update public.credit_note_refunds set amount_cents = 1 returning 1'), 9)],
          (select array[count(*) filter (where member_id = pg_temp.u(203))::text, count(*) filter (where member_id = pg_temp.u(204))::text, count(*)::text, 'ERR 42501'] from public.credit_note_refunds),
          'a customer reads their own parts, the owner all, and nobody writes them');
select is(jsonb_array_length(pg_temp.run_as(1, format('select public.accounting_source_snapshot_v1(%L, %L, %L)::text', pg_temp.u(101), pg_temp.today() - 200, pg_temp.today()))::jsonb -> 'credit_note_refunds'),
          (select count(*)::int from public.credit_note_refunds), 'the export gets every part');

select is((select jsonb_object_agg(m ->> 'invoice_id', (m ->> 'kept_credit_cents')::bigint)
             from jsonb_array_elements(pg_temp.run_as(1, format('select public.accounting_source_snapshot_v1(%L, %L, %L)::text', pg_temp.u(101), pg_temp.today() - 200, pg_temp.today()))::jsonb -> 'matches') m
            where (m ->> 'kept_credit_cents')::bigint <> 0),
          (select jsonb_object_agg(k.invoice_id, k.cents)
             from (select p.invoice_id, sum(p.amount_cents)::bigint as cents from public.invoice_match_payments p
                    where p.payment_ledger_id in (select r.ledger_id from public.credit_note_refunds r where r.way = 'credit') group by 1) k),
          'the export tells what an invoice paid from a kept credit');
select ok(exists (select 1 from public.invoice_match_payments p join public.credit_note_refunds r on r.ledger_id = p.payment_ledger_id and r.way = 'credit'), 'fixture: one was paid from a kept credit');
select is((select string_agg(distinct pg_temp.run_as(3, format('select public.invoice_paid_from_kept_credit_cents(%L)::text', p.invoice_id)), ',')
             from public.invoice_match_payments p join public.credit_note_refunds r on r.ledger_id = p.payment_ledger_id and r.way = 'credit'), '0', 'a customer is not told it');
-- three documents above were given a match by hand, with no money behind it: the check has to name them, and no other
select is((select string_agg(d ->> 'number', ', ' order by d ->> 'number')
             from jsonb_array_elements(pg_temp.run_as(1, format('select public.period_check_v1(%L, %L, %L, %L)::text', pg_temp.u(101),
                    (select s.id from public.sites s where s.workspace_id = pg_temp.u(101) and s.is_default), pg_temp.today() - 300, pg_temp.today()))::jsonb
                  #> '{receivables,differences}') d), 'N-331, N-360, N-390', 'the check of the period names what has no money behind it, and no credit note paid back in parts');
-- ── the codes of the refusals ──
select is(array[pg_temp.run_as(1, format('select public.request_refund_v1(%L, %L)::text', pg_temp.u(999), pg_temp.u(1990))),
                pg_temp.run_as(4, format('select public.request_refund_v1(%L, %L)::text', pg_temp.u(371), pg_temp.u(1991))),
                pg_temp.run_as(1, format('select public.request_refund_v1(%L, null)::text', pg_temp.u(371))),
                pg_temp.run_as(1, format('select public.request_refund_v1(%L, %L, %L)::text', pg_temp.u(371), pg_temp.u(1072), 'other'))],
          array['ERR DKB02', 'ERR DKN01', 'ERR DKB02', 'ERR DKG30'], 'an unknown credit note, no right, no request id, a request id of another payout');
-- ── a preview takes back only itself ──
create function pg_temp.inner_error() returns trigger language plpgsql as $f$ begin raise exception 'from inside' using errcode = 'DKGZZ', detail = 'inner'; end $f$;
grant execute on function pg_temp.inner_error() to public;
create trigger zz_inner_error before insert on public.invoices for each row execute function pg_temp.inner_error();
select is(pg_temp.preview(current_setting('t.g'), '1'), 'ERR DKGZZ inner', 'an error of the preview''s own code from inside is not taken for the preview');
drop trigger zz_inner_error on public.invoices;
select ok(pg_temp.preview(current_setting('t.g'), '1') like '{%', 'and the same preview answers without it');

-- ── the number of a part: as recorded, not by its day ──
-- what the books name each payout of credit note 791: days before today, amount and the part where one is told
create function pg_temp.numbered() returns text language sql as $f$
  select string_agg(concat_ws(' ', pg_temp.today() - (p ->> 'date')::date, p -> 'lines' -> 0 ->> 'credit_cents', p ->> 'part'), ', ' order by p ->> 'date')
    from jsonb_array_elements(pg_temp.run_as(1, format('select public.compute_postings(%L, %L, %L, %L)::text', pg_temp.u(101),
           (select s.id from public.sites s where s.workspace_id = pg_temp.u(101) and s.is_default), pg_temp.today() - 60, pg_temp.today()))::jsonb -> 'postings') p
   where p ->> 'document_number' = 'N-791' and p ->> 'kind' = 'refund'
$f$;
-- records a part p_n seconds after the start: one transaction stamps all its rows alike
create function pg_temp.recorded(p_req int, p_n int, p_cents int, p_age int) returns text language plpgsql as $f$
declare v text := pg_temp.back_paid(p_req, 791, p_cents, p_age, 'cash');
begin
  alter table public.credit_note_refunds disable trigger zz_system_columns_stamp;
  update public.credit_note_refunds set created_datetime = now() + make_interval(secs => p_n), modified_datetime = now() + make_interval(secs => p_n)
   where invoice_id = pg_temp.u(791) and amount_cents = p_cents;
  alter table public.credit_note_refunds enable trigger zz_system_columns_stamp;
  return v;
end $f$;
do $$ begin perform pg_temp.doc(790, 10000, null, 50); perform pg_temp.paid(790, 10000); perform pg_temp.doc(791, -6000, 790, 40);
  perform pg_temp.recorded(2080, 1, 2000, 20); perform pg_temp.recorded(2081, 2, 1500, 10); end $$;
select set_config('t.numbered', pg_temp.numbered(), true);
select is(current_setting('t.numbered') || ' | ' || pg_temp.recorded(2082, 3, 500, 25) || ' | ' || pg_temp.numbered(),
          '20 2000, 10 1500 2 | applied | 25 500 3, 20 2000, 10 1500 2', 'a part recorded later with an earlier day leaves the others their numbers');
select is((select string_agg(r ->> 'amount_cents', ', ' order by (r ->> 'created_datetime')::timestamptz)
             from jsonb_array_elements(pg_temp.run_as(1, format('select public.accounting_source_snapshot_v1(%L, %L, %L)::text', pg_temp.u(101), pg_temp.today() - 60, pg_temp.today()))::jsonb -> 'credit_note_refunds') r
            where r ->> 'invoice_id' = pg_temp.u(791)::text), '2000, 1500, 500', 'the export tells when each part was recorded');

-- ── an assistant and a closed period ──
create function pg_temp.assistant_refund() returns text language plpgsql as $f$
begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(1), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  perform public.mcp_op_request_refund(null, jsonb_build_object('invoice_id', pg_temp.u(371)));
  return 'paid';
exception when others then
  return sqlstate || ' ' || (public.mcp_outcome_of(sqlstate, sqlerrm) #>> '{data,reason}');
end $f$;
insert into public.book_periods (workspace_id, period_from, period_to, reason) values (pg_temp.u(101), pg_temp.today() - 1, pg_temp.today() + 1, 'owner');
select is(pg_temp.assistant_refund(), 'DK409 this payment is dated inside a closed period of the books: it is booked in the open period',
          'an assistant reads a closed period as a conflict with its reason');

select * from finish();
rollback;
