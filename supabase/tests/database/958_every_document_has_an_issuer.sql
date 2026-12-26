-- SPDX-License-Identifier: AGPL-3.0-or-later
--
-- Every document has an issuer, and the journal of a period leaves none out in silence.
--   * A business is born with the site that stands for the business itself, with its name and country, and so is its
--     test twin; its first invoice, its first bill and the payment of that bill are in its journal.
--   * A business of before gets one: without any site a new one, with sites but no default the oldest in its own
--     country. The address goes to the business only where it has none, no document is written again, and a second run
--     changes nothing.
--   * A document counts on the day of the business's time zone: 1 January 00:30 in Paris is the new year's.
--   * A period closed while the books counted in UTC keeps its documents, also after it was reopened.
--   * What no issuer answers for is counted and named, and is not among the entries.
--   * A configuration copied from another business never moves the default site and never adds a second one.
-- Rolled back.
begin;
select plan(39);

-- ── people and helpers ──
create function pg_temp.u(n int) returns uuid language sql as $$
  select ('00000000-0000-4000-8000-' || lpad((54550000 + n)::text, 12, '0'))::uuid
$$;
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'u' || n || '@issuer.test', '',
       now(), now(), now() from unnest(array[1, 2]) n;

create function pg_temp.act(p_user int) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims', jsonb_build_object(
    'sub', pg_temp.u(p_user), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  execute 'set local role authenticated';
end;
$$;
-- [p_sql]'s answer as the person [p_user].
create function pg_temp.call(p_user int, p_sql text) returns jsonb language plpgsql as $$
declare v jsonb;
begin
  perform set_config('request.jwt.claims', jsonb_build_object(
    'sub', pg_temp.u(p_user), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  execute p_sql into v;
  return v;
end;
$$;
-- An issued invoice of 120.00 (20 %) that names no site: the server stamps the issuer, or leaves it empty.
create function pg_temp.invoice(p_ws uuid, p_number text, p_at timestamptz) returns uuid language sql as $$
  insert into public.invoices (workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency,
                               member_name, workspace_name, issuer_name, signature, issued_at, vat_totals)
  select p_ws, m.id, m.id, p_number, 'T',
         '[{"kind": "subscription", "label": "S", "amount_cents": 12000, "vat_percent": 20}]', 12000, 'EUR',
         'Ana', 'w', 'Flo', 'sig', p_at,
         '[{"percent": 20, "category": "S", "gross_cents": 12000, "net_cents": 10000, "vat_cents": 2000}]'
    from public.members m where m.workspace_id = p_ws and m.user_id = pg_temp.u(1)
  returning id;
$$;
-- An approved supplier bill: written and submitted by the first person, decided by the second.
create function pg_temp.bill(p_ws uuid, p_ref text, p_day date) returns text language plpgsql as $$
declare v_id text;
begin
  v_id := pg_temp.call(1, format('select public.save_purchase_draft_v1(%L, %L, 0, %L::jsonb)', p_ws, gen_random_uuid(),
    jsonb_build_object('kind', 'bill', 'supplier_id', (select s.id from public.suppliers s where s.workspace_id = p_ws),
      'original_reference', p_ref, 'original_date', p_day, 'due_on', p_day + 30, 'payer_kind', 'unpaid',
      'lines', jsonb_build_array(jsonb_build_object('description', 'Paper', 'gross_cents', 6000, 'net_cents', 5000,
        'tax_cents', 1000, 'tax_rate_percent', 20, 'recoverable_tax_cents', 1000,
        'nonrecoverable_tax_cents', 0)))::text)) ->> 'purchase_id';
  perform pg_temp.call(1, format('select public.submit_purchase_v1(%L, %L, 1, %L)', p_ws, v_id, gen_random_uuid()));
  perform pg_temp.call(2, format('select public.decide_purchase_v1(%L, %L, %s, true, %L, %L)', p_ws, v_id,
    (select revision from public.purchase_documents where id = v_id::uuid), '', gen_random_uuid()));
  return v_id;
end;
$$;
-- The bill [p_bill] paid in full on [p_day].
create function pg_temp.pay(p_ws uuid, p_bill text, p_day date) returns jsonb language plpgsql as $$
declare o public.purchase_obligations;
begin
  perform pg_temp.call(1, 'select null::jsonb');  -- the first person reads the payable
  select * into o from public.purchase_obligations where purchase_id = p_bill::uuid;
  return pg_temp.call(1, format('select public.record_supplier_payment_v1(%L, %L, 6000, %s, %L, %L, ''bank_transfer'', ''wire'')',
    p_ws, o.id, o.revision, gen_random_uuid(), p_day));
end;
$$;
-- What a business answers from its journal of [p_from] to [p_to], for its default site or the site [p_site].
create function pg_temp.books(p_ws uuid, p_from date, p_to date, p_site uuid default null) returns jsonb language sql as $$
  select pg_temp.call(1, format('select public.compute_postings(%L, %L, %L, %L)', p_ws,
    coalesce(p_site, (select s.id from public.sites s where s.workspace_id = p_ws and s.is_default)), p_from, p_to))
$$;
-- The entries of invoices, bills and their payments as kind:number:day, in the journal's order.
create function pg_temp.entries(p_books jsonb) returns text language sql as $$
  select coalesce(string_agg((p ->> 'kind') || ':' || (p ->> 'document_number') || ':' || (p ->> 'date'), ' ' order by n), '')
    from jsonb_array_elements(p_books -> 'postings') with ordinality z(p, n)
   where p ->> 'kind' in ('invoice', 'receipt', 'write_off', 'supplier_bill', 'supplier_payment')
$$;
-- The documents nobody issues, as first number:count, or nothing.
create function pg_temp.orphans(p_books jsonb) returns text language sql as $$
  select coalesce(string_agg((b ->> 'subject') || ':' || (b ->> 'count'), ' '), 'none')
    from jsonb_array_elements(p_books -> 'blockers') b where b ->> 'block' = 'documents_without_issuer'
$$;
-- A business's sites as name:country, the default one with a star, oldest first.
create function pg_temp.sites(p_ws uuid) returns text language sql as $$
  select string_agg(s.name || ':' || s.country_code || case when s.is_default then '*' else '' end, ' ' order by s.created_at, s.name)
    from public.sites s where s.workspace_id = p_ws
$$;
create function pg_temp.id(p_key text) returns uuid language sql as $$ select current_setting('t.' || p_key)::uuid $$;
grant execute on all functions in schema pg_temp to authenticated, anon;

-- ── born with its issuer ──
select pg_temp.act(1);
select set_config('t.pair', public.create_workspace('Atelier Neuf', 'FR', 'EUR', 'Europe/Paris', 'dev', true, null)::text, true);
select set_config('t.new', public.create_workspace('Boutique Neuve', 'FR', 'EUR', 'Europe/Paris', 'dev', false, null)::text, true);
reset role;
update public.workspaces set feature_flags = coalesce(feature_flags, '{}') || '{"environmentPairs": true}' where id = pg_temp.id('new');
select pg_temp.act(1);
select set_config('t.twin', public.create_workspace_twin(pg_temp.id('new'))::text, true);
reset role;

select is(pg_temp.sites(pg_temp.id('pair')), 'Atelier Neuf:FR*', 'a new business is born with its default site');
select is((select string_agg(w.environment || ' ' || pg_temp.sites(w.id), ', ' order by w.environment) from public.workspaces w
            where w.pair_id = (select p.pair_id from public.workspaces p where p.id = pg_temp.id('pair'))),
  'dev Atelier Neuf:FR*, prod Atelier Neuf:FR*', 'the business born beside it has its own');
select is(pg_temp.sites(pg_temp.id('twin')), 'Boutique Neuve:FR*', 'a twin made later has exactly one site, the default');
select is(public.ensure_default_site(pg_temp.id('new')),
  (select s.id from public.sites s where s.workspace_id = pg_temp.id('new') and s.is_default),
  'asking again answers the site the business has');
select is(pg_temp.sites(pg_temp.id('new')), 'Boutique Neuve:FR*', 'and makes no second one');

-- ── its first documents are in its journal ──
update public.workspaces
   set feature_flags = coalesce(feature_flags, '{}'::jsonb) || '{"moneyTab": true, "invoicing": true, "accountingBook": true,
         "purchases": true, "supplyExpenses": true, "scheduledExpenses": true, "inputVat": true, "vatManagement": true}',
       invoice_legal = '{"vat_tax_point": "invoice", "vat_exigibility": "invoice"}'
 where id = pg_temp.id('new');
insert into public.members (workspace_id, user_id, is_owner, is_admin, status)
values (pg_temp.id('new'), pg_temp.u(2), false, true, 'active');
insert into public.suppliers (workspace_id, supplier_number, name, status)
values (pg_temp.id('new'), '1', 'Fournitures SA', 'active');
do $$
begin
  perform pg_temp.invoice(pg_temp.id('new'), 'NEW-1', '2026-04-05 10:00+00');
end $$;
select pg_temp.act(1);
do $$
begin
  perform pg_temp.pay(pg_temp.id('new'), pg_temp.bill(pg_temp.id('new'), 'F-1', '2026-04-06'), '2026-04-10');
end $$;
reset role;
select is(pg_temp.entries(pg_temp.books(pg_temp.id('new'), '2026-04-01', '2026-04-30')),
  'invoice:NEW-1:2026-04-05 supplier_bill:F-1:2026-04-06 supplier_payment:F-1:2026-04-10',
  'the invoice a new business issues, the bill it gets and the payment of that bill are in its journal');
select is(pg_temp.orphans(pg_temp.books(pg_temp.id('new'), '2026-04-01', '2026-04-30')), 'none', 'and nothing is left out');

-- ── 1 January, 00:30 in Paris ──
do $$
declare v_id uuid;
begin
  v_id := pg_temp.invoice(pg_temp.id('new'), 'NIGHT', '2025-12-31 23:30+00');
  insert into public.invoice_matches (workspace_id, invoice_id, paid_cents, resolution, matched_at, writeoff_at)
  values (pg_temp.id('new'), v_id, 7000, 'under_accepted', '2026-01-31 23:30+00', '2026-02-28 23:30+00');
end $$;
select is(pg_temp.entries(pg_temp.books(pg_temp.id('new'), '2025-01-01', '2025-12-31')), '',
  'an invoice of 1 January 00:30 is not in the old year');
select is(pg_temp.entries(pg_temp.books(pg_temp.id('new'), '2026-01-01', '2026-01-31')), 'invoice:NIGHT:2026-01-01',
  'it is in the new year, on 1 January');
select is(pg_temp.entries(pg_temp.books(pg_temp.id('new'), '2026-02-01', '2026-02-28')), 'receipt:NIGHT:2026-02-01',
  'its payment of 1 February 00:30 is in February');
select is(pg_temp.entries(pg_temp.books(pg_temp.id('new'), '2026-03-01', '2026-03-31')), 'write_off:NIGHT:2026-03-01',
  'and the rest written off on 1 March 00:30 is in March');
select is(public.posting_day('2026-01-01 03:00+00', 'America/New_York', '{}'), '2025-12-31'::date,
  'west of Greenwich the evening belongs to the day before');
select is(public.posting_day('2026-01-01 03:00+00', 'America/New_York', '{[2025-12-01,2026-01-01)}'), '2026-01-01'::date,
  'and never moves into a period closed under the former count');

-- ── a period closed while the books counted in UTC ──
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, environment, feature_flags, invoice_legal)
select pg_temp.u(n), name, 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), 'dev',
       '{"moneyTab": true, "invoicing": true, "accountingBook": true, "purchases": true, "supplyExpenses": true,
         "scheduledExpenses": true, "inputVat": true, "vatManagement": true, "multiSite": true}',
       '{"vat_tax_point": "invoice", "vat_exigibility": "invoice"}'
  from (values (101, 'Ancienne'), (102, 'Sans site'), (103, 'Boismont'), (104, 'Adresse'), (105, 'Frontalier'),
               (106, 'Premier')) x(n, name);
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status)
select pg_temp.u(200 + w * 10 + p), pg_temp.u(w), pg_temp.u(p), p = 1, true, 'active'
  from generate_series(101, 106) w, unnest(array[1, 2]) p;
insert into public.sites (workspace_id, name, country_code, is_default) values (pg_temp.u(101), 'Ancienne', 'FR', true);
do $$
begin
  perform pg_temp.invoice(pg_temp.u(101), 'OLD-NOV', '2025-11-30 23:30+00');
  perform pg_temp.invoice(pg_temp.u(101), 'OLD-DEC', '2025-12-31 23:30+00');
  perform pg_temp.invoice(pg_temp.u(101), 'OLD-JAN', '2026-01-31 23:30+00');
end $$;
insert into public.book_periods (id, workspace_id, period_from, period_to, reason, days_in_utc) values
  (pg_temp.u(301), pg_temp.u(101), '2025-12-01', '2025-12-31', 'owner', true),
  (pg_temp.u(302), pg_temp.u(101), '2026-01-01', '2026-01-31', 'owner', false);
select is(pg_temp.entries(pg_temp.books(pg_temp.u(101), '2025-12-01', '2025-12-31')), 'invoice:OLD-DEC:2025-12-31',
  'a period closed under the former count keeps exactly the documents it was exported with');
select is(pg_temp.entries(pg_temp.books(pg_temp.u(101), '2025-11-01', '2025-11-30')), 'invoice:OLD-NOV:2025-11-30',
  'a document of the evening before it stays outside');
select is(pg_temp.entries(pg_temp.books(pg_temp.u(101), '2026-01-01', '2026-01-31')), '',
  'the period after it counts in the business''s time zone and takes nothing twice');
select is(pg_temp.entries(pg_temp.books(pg_temp.u(101), '2026-02-01', '2026-02-28')), 'invoice:OLD-JAN:2026-02-01',
  'a period closed since then counts in the business''s time zone as well');
update public.book_periods set reopened_at = now(), reopened_by_member_id = pg_temp.u(200 + 1010 + 1), reopen_reason = 'late'
 where id = pg_temp.u(301);
select is(pg_temp.entries(pg_temp.books(pg_temp.u(101), '2025-12-01', '2026-01-31')), 'invoice:OLD-DEC:2025-12-31',
  'reopening it moves no document into the closed month after it');
select is((select count(*)::int from public.book_periods where not days_in_utc and not issuer_missing and id = pg_temp.u(302)), 1,
  'a period says it was closed under the former rules only when it was');

-- ── the businesses of before ──
insert into public.sites (id, workspace_id, name, street, postal_code, city, country_code, legal_id, vat_id, created_at) values
  (pg_temp.u(401), pg_temp.u(103), 'Moulin', '3 rue du Moulin', '34200', 'Sète', '', '111', 'FR111', '2025-02-01'),
  (pg_temp.u(402), pg_temp.u(103), 'Annexe', '9 quai Nord', '34110', 'Frontignan', 'FR', '', '', '2025-06-01'),
  (pg_temp.u(403), pg_temp.u(104), 'Lieu', '1 place Haute', '75001', 'Paris', 'FR', '', '', '2025-02-01'),
  (pg_temp.u(404), pg_temp.u(105), 'Kehl', 'Hauptstrasse 1', '77694', 'Kehl', 'DE', '', '', '2025-02-01'),
  (pg_temp.u(405), pg_temp.u(105), 'Filiale', '2 rue Neuve', '67000', 'Strasbourg', 'FR', '444', '', '2025-03-01');
update public.workspaces set legal_id = '333' where id = pg_temp.u(105);
update public.workspaces set street = '12 rue Basse', postal_code = '59000', city = 'Lille', legal_id = '222'
 where id = pg_temp.u(104);
insert into public.suppliers (workspace_id, supplier_number, name, status) values (pg_temp.u(103), '1', 'Fournitures SA', 'active');
do $$
begin
  perform pg_temp.invoice(pg_temp.u(103), 'B-1', '2026-04-05 10:00+00');
  perform pg_temp.invoice(pg_temp.u(103), 'B-2', '2026-04-07 10:00+00');
  perform pg_temp.invoice(pg_temp.u(103), 'B-MAY', '2026-05-07 10:00+00');
end $$;
select pg_temp.act(1);
do $$
begin
  perform pg_temp.pay(pg_temp.u(103), pg_temp.bill(pg_temp.u(103), 'F-9', '2026-04-06'), '2026-04-10');
end $$;
reset role;

-- without a default site: counted and named, not silently absent
select set_config('t.none', pg_temp.books(pg_temp.u(103), '2026-04-01', '2026-04-30', pg_temp.u(401))::text, true);
select is(pg_temp.orphans(current_setting('t.none')::jsonb), 'B-1:3',
  'documents nobody issues are named: the first one''s number and how many there are');
select is(pg_temp.entries(current_setting('t.none')::jsonb), '', 'and are not among the entries of another site');

-- the upgrade's own statement, run twice
do $$
begin
  for i in 1..2 loop
    perform public.ensure_default_site(w.id) from public.workspaces w
     where w.id between pg_temp.u(101) and pg_temp.u(105)
       and not exists (select 1 from public.sites s where s.workspace_id = w.id and s.is_default);
  end loop;
end $$;
select is(pg_temp.sites(pg_temp.u(101)), 'Ancienne:FR*', 'a business with a default site keeps it');
select is(pg_temp.sites(pg_temp.u(102)), 'Sans site:FR*', 'a business without a site gets one with its name and country');
select is(pg_temp.sites(pg_temp.u(103)), 'Moulin:FR* Annexe:FR', 'of sites without a default the oldest becomes it, in the business''s country');
select is((select (w.street, w.postal_code, w.city, w.legal_id, w.vat_id)::text from public.workspaces w where w.id = pg_temp.u(103)),
  '("3 rue du Moulin",34200,Sète,111,FR111)', 'its address and numbers go to a business that has none');
select is((select (w.street, w.postal_code, w.city, w.legal_id)::text from public.workspaces w where w.id = pg_temp.u(104)),
  '("12 rue Basse",59000,Lille,222)', 'a business with an address keeps its own');
select is(pg_temp.sites(pg_temp.u(105)), 'Kehl:DE Filiale:FR Frontalier:FR*',
  'a site abroad, or one with another company''s number, does not stand for the business, which gets its own');

-- ── the journal of a business of before ──
select is(pg_temp.entries(pg_temp.books(pg_temp.u(103), '2026-04-01', '2026-04-30')),
  'invoice:B-1:2026-04-05 supplier_bill:F-9:2026-04-06 invoice:B-2:2026-04-07 supplier_payment:F-9:2026-04-10',
  'then every document of the month is in the journal');
select is(pg_temp.orphans(pg_temp.books(pg_temp.u(103), '2026-04-01', '2026-04-30')), 'none', 'and none is left out');
select is((select count(*)::int from public.invoices i where i.workspace_id = pg_temp.u(103) and i.site_id is null), 3,
  'the issued invoices themselves were not written again');

-- a period that was closed and exported while the business had no default site
insert into public.book_periods (id, workspace_id, period_from, period_to, reason, days_in_utc, issuer_missing)
values (pg_temp.u(303), pg_temp.u(103), '2026-05-01', '2026-05-31', 'owner', true, true);
select is((select pg_temp.entries(b) || '/' || pg_temp.orphans(b) from pg_temp.books(pg_temp.u(103), '2026-05-01', '2026-05-31') b),
  '/B-MAY:1', 'a period closed and exported without its documents keeps its content, and says which are missing');
update public.book_periods set reopened_at = now(), reopened_by_member_id = pg_temp.u(200 + 1030 + 1), reopen_reason = 'complete it'
 where id = pg_temp.u(303);
select is((select pg_temp.entries(b) || '/' || pg_temp.orphans(b) from pg_temp.books(pg_temp.u(103), '2026-05-01', '2026-05-31') b),
  'invoice:B-MAY:2026-05-07/none', 'once reopened it takes them in');

-- ── the first site somebody writes ──
select pg_temp.act(1);
do $$
begin
  perform public.upsert_site(pg_temp.u(106), null, 'Premier', '1 rue A', '34200', 'Sète', 'FR', '');
  perform public.upsert_site(pg_temp.u(106), null, 'Second', '2 rue B', '34200', 'Sète', 'FR', '');
end $$;
reset role;
select is((select string_agg(s.name, ',') from public.sites s where s.workspace_id = pg_temp.u(106) and s.is_default), 'Premier',
  'the first site becomes the default, the second does not');

-- ── a configuration copied from another business ──
select set_config('t.own', (select s.id::text from public.sites s where s.workspace_id = pg_temp.u(106) and s.is_default), true);
select set_config('t.cfg', pg_temp.call(1, format('select public.export_workspace_configuration(%L)', pg_temp.u(103)))::text, true);
select pg_temp.call(1, format('select public.import_workspace_configuration(%L, %L::jsonb, ''merge'')', pg_temp.u(106),
  current_setting('t.cfg')));
select is(pg_temp.sites(pg_temp.u(106)), 'Annexe:FR Premier:FR* Second:FR',
  'merging adds the other business''s second address, not the site that stands for that business');
select is((select s.street from public.sites s where s.id = pg_temp.id('own')), '1 rue A', 'and leaves the default site''s address');
select pg_temp.call(1, format('select public.import_workspace_configuration(%L, %L::jsonb, ''mirror'')', pg_temp.u(106),
  current_setting('t.cfg')));
select is(pg_temp.sites(pg_temp.u(106)), 'Annexe:FR Moulin:FR* Second:FR',
  'a mirror gives the default site the name and address of the file''s');
select ok((select s.is_default from public.sites s where s.id = pg_temp.id('own')),
  'and it is still the same site, so its documents keep their issuer');

-- ── who may call the parts ──
select ok(not has_function_privilege('authenticated', 'public.ensure_default_site(uuid)', 'execute'),
  'no client appoints a default site');
select ok(not has_function_privilege('authenticated', 'public.posting_day(timestamptz, text, datemultirange)', 'execute'),
  'no client calls the day of a posting');

select * from finish();
rollback;
