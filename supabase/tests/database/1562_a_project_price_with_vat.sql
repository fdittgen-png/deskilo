-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The price of an hour or a sale on a project with the VAT in it: the invoice says the price as it was typed, and the sales of the project are
-- what that invoice says before VAT, to the cent. Rolled back.
begin;
select plan(28);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00001562' || lpad(n::text, 4, '0'))::uuid;
$$;
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'vat1562-' || n || '@example.test', '', now(), now(), now()
  from generate_series(1, 6) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, vat_regime, vat_id, legal_id, street, city, postal_code, address, tax_exemption_reason)
select pg_temp.u(n), 'Amounts ' || n, country, currency, zone, pg_temp.u(1),
    '{"invoicing": true, "standaloneInvoicing": true, "purchases": true, "services": true, "stockManagement": true, "vatManagement": true, "supplyClassification": true, "viesVerification": true}',
    regime, vat, legal, '4 avenue de Castelnau', 'Pézenas', '34120', '4 avenue de Castelnau, 34120 Pézenas', reason
  from (values (101, 'FR', 'EUR', 'Europe/Paris', 'vat_registered', 'FR40303265045', '30326504500014', ''),
    (102, 'FR', 'JPY', 'Asia/Tokyo', 'not_subject', '', '1234567890123', 'No consumption tax'), (103, 'FR', 'TND', 'Africa/Tunis', 'not_subject', '', '1234567A', 'Hors champ'),
    (104, 'DE', 'EUR', 'Europe/Berlin', 'vat_registered', 'DE136695976', 'HRB 1', ''),
    (105, 'FR', 'EUR', 'Europe/Paris', 'not_subject', '', '30326504500014', 'TVA non applicable, art. 293 B du CGI')) v(n, country, currency, zone, regime, vat, legal, reason);
update public.workspaces set vat_regime_confirmed_at = now() where id in (select pg_temp.u(n) from generate_series(101, 105) n);
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
select pg_temp.u(100 + n), pg_temp.u(n), pg_temp.u(1), true, true, 'active', '2026-01-01' from generate_series(101, 105) n;
-- the customers: 211 to 215 at home in each business; of 101 also one in Germany with a number, one without the check, one in Switzerland
insert into public.members (id, workspace_id, user_id, status, joined_at)
select pg_temp.u(110 + n), pg_temp.u(n), pg_temp.u(2), 'active', timestamptz '2026-01-01' from generate_series(101, 105) n
union all select pg_temp.u(220 + n), pg_temp.u(101), pg_temp.u(n), 'active', '2026-01-01' from generate_series(3, 5) n;
update public.members set customer_capacity = 'business' where id in (pg_temp.u(223), pg_temp.u(224), pg_temp.u(225));
insert into public.profiles (id, display_name, company, street, postal_code, city, country_code, vat_id)
select pg_temp.u(n), 'Customer ' || n, company, '1 rue Haute', '34120', 'Pézenas', country, vat from (values
  (2, '', '', ''), (3, 'Kunde GmbH', 'DE', 'DE123456789'), (4, 'Neu GmbH', 'DE', 'DE987654321'), (5, 'Käufer AG', 'CH', '')) v(n, company, country, vat)
  on conflict (id) do update set display_name = excluded.display_name, company = excluded.company, street = excluded.street, postal_code = excluded.postal_code,
    city = excluded.city, country_code = excluded.country_code, vat_id = excluded.vat_id;
select set_config('request.jwt.claims', '{}', true);
do $$ begin perform public.record_vies_check(pg_temp.u(223), 'DE123456789', 'valid', 'C1', ''); end $$;
do $$ begin perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(1), 'role', 'authenticated', 'aal', 'aal2')::text, true); end $$;
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, active, valid_from) values
  (pg_temp.u(301), pg_temp.u(101), 'Standard', 20, 'S', true, true, '2000-01-01'), (pg_temp.u(302), pg_temp.u(101), 'Reduced', 10, 'S', false, true, '2000-01-01'),
  (pg_temp.u(304), pg_temp.u(104), 'Standard', 19, 'S', true, true, '2000-01-01');
insert into public.services (id, workspace_id, name, price_cents, active, inventory_unit, tracking, stockable, tag_mode, vat_rate_id, stock) values
  (pg_temp.u(402), pg_temp.u(101), 'Book', 2000, true, 'piece', 'none', true, 'none', pg_temp.u(302), 900);
insert into public.freelance_projects (id, workspace_id, customer, title, starts, supply)
select pg_temp.u(n), pg_temp.u(w), pg_temp.u(c), 'P', '2026-01-05', 'general' from (values
  (501, 101, 211), (502, 101, 211), (503, 101, 211), (504, 101, 223), (505, 105, 215), (506, 101, 211)) v(n, w, c);

update public.profiles set country_code = 'FR' where id = pg_temp.u(2);

-- what the owner is answered in business b, or the code and the detail of the refusal
create function pg_temp.got(b int, op text, data jsonb) returns jsonb language plpgsql as $f$
declare detail text; begin
  return public.project_work_v1(pg_temp.u(b), op, data);
exception when others then get stacked diagnostics detail = pg_exception_detail; return to_jsonb(sqlstate || ' ' || coalesce(detail, ''));
end $f$;
-- a time of so many minutes at a price on project p, with what the case adds
create function pg_temp.time_at(b int, p int, n int, p_minutes int, price numeric, more jsonb) returns jsonb language sql as $f$
  select pg_temp.got(b, 'add', jsonb_build_object('id', pg_temp.u(n), 'project', pg_temp.u(p), 'kind', 'Time', 'label', 'W' || n, 'day', '2026-03-10',
    'minutes', p_minutes, 'sell', price) || more)
$f$;
-- one figure of the sales on the page of a project
create function pg_temp.sales(b int, p int, what text) returns bigint language sql as $f$
  select (pg_temp.got(b, 'overview', jsonb_build_object('project', pg_temp.u(p))) #>> array['sales', what])::bigint
$f$;
-- everything that is ready on project p invoiced and issued: its total and what it says before VAT
create function pg_temp.invoiced(b int, p int) returns text language plpgsql as $f$
declare made jsonb; doc uuid; begin
  made := pg_temp.got(b, 'invoice', jsonb_build_object('project', pg_temp.u(p), 'request_id', gen_random_uuid()));
  if made ->> 'draft_id' is null then return made::text; end if;
  update public.standalone_invoice_drafts d set due_on = public.workspace_today(d.workspace_id) where d.id = (made ->> 'draft_id')::uuid;
  select (public.issue_standalone_invoice_v1(d.workspace_id, d.id, d.revision, gen_random_uuid()) ->> 'invoice_id')::uuid into doc
    from public.standalone_invoice_drafts d where d.id = (made ->> 'draft_id')::uuid;
  return (select i.total_cents || ' ' || coalesce(public.kpi_invoice_net(i.vat_totals), i.total_cents) from public.invoices i where i.id = doc);
end $f$;
create function pg_temp.stands(n int) returns text language sql volatile as $f$
  select concat_ws(' ', billable::text, coalesce(trim_scale(sell)::text, '-'), sell_gross::text) from public.project_entries where id = pg_temp.u(n)
$f$;

-- 120 hours at 50.00 with 20 % VAT in it
select is(pg_temp.time_at(101, 501, 601, 7200, 50, '{"sell_gross": true}'), '{}'::jsonb, 'an hour may cost 50.00 with the VAT in it');
select is(pg_temp.stands(601), 'true 50 true', 'the price stays the number that was typed');
select is(pg_temp.sales(101, 501, 'ready'), 500000::bigint, '120 such hours are sales of 5,000.00 before VAT');
select is((select e - 'id' from jsonb_array_elements(pg_temp.got(101, 'entries', jsonb_build_object('project', pg_temp.u(501))) -> 'entries') e) #>> '{sell_net}',
  '500000', 'the entry says what it comes to before VAT');
select is(pg_temp.invoiced(101, 501), '600000 500000', 'its invoice is one of 6,000.00, and 5,000.00 before VAT');
select is((select l ->> 'basis' || ' ' || (l ->> 'unit_price')::numeric::int from public.standalone_invoice_drafts d, jsonb_array_elements(d.lines) l
  where d.id = (select invoice from public.project_entries where id = pg_temp.u(601))), 'gross 50', 'the line of the draft has the choice and the price as typed');
select is((select sum(value::bigint) from jsonb_each_text(pg_temp.got(101, 'overview', jsonb_build_object('project', pg_temp.u(501))) -> 'sales')), 500000::numeric,
  'invoiced, the sales are the same');

-- odd amounts over many entries, two rates, and prices with and without VAT beside each other
select is((select count(*) from generate_series(1, 60) n where pg_temp.time_at(101, 502, 1000 + n, 7 + n * 11, 33.33 + n * 0.07, jsonb_build_object('sell_gross', n % 3 <> 0)) = '{}'),
  60::bigint, 'sixty times at odd prices, two of three with the VAT in them');
select is((select count(*) from generate_series(1, 20) n where pg_temp.got(101, 'add', jsonb_build_object('id', pg_temp.u(1100 + n), 'project', pg_temp.u(502), 'kind', 'Sale',
  'label', 'B' || n, 'day', '2026-03-11', 'minutes', 1, 'sell', 7.77 + n * 0.13, 'quantity', n, 'item', pg_temp.u(402), 'sell_gross', n % 2 = 0)) = '{}'), 20::bigint,
  'twenty sales of an item with a rate of its own');
create temp table told as select pg_temp.sales(101, 502, 'ready') ready, pg_temp.invoiced(101, 502) invoice;
select is(split_part((select invoice from told), ' ', 2), (select ready::text from told), 'the sales of the project are what the invoice says before VAT, to the cent');
select is((select sum(value::bigint)::bigint from jsonb_each_text(pg_temp.got(101, 'overview', jsonb_build_object('project', pg_temp.u(502))) -> 'sales')),
  (select ready from told), 'and stay so once it is issued');
select is((select jsonb_array_length(i.vat_totals)::bigint from public.invoices i where i.id = (select d.issued_invoice_id
  from public.standalone_invoice_drafts d where d.id = (select invoice from public.project_entries where id = pg_temp.u(1101)))), 2::bigint, 'two rates stand on it');

-- a price given later brings the choice with it
do $$ begin perform pg_temp.got(101, 'add', jsonb_build_object('id', pg_temp.u(610), 'project', pg_temp.u(503), 'kind', 'Time', 'label', 'Later', 'day', '2026-03-10', 'minutes', 60, 'billable', false)); end $$;
select is(pg_temp.stands(610), 'false - false', 'time without a price has no choice');
select is(pg_temp.time_at(101, 503, 611, 60, null, '{"billable": false, "sell_gross": true}') #>> '{}', 'DKG11 {"field": "sell_gross", "reason": "unexpected"}', 'nor may it bring one');
create function pg_temp.priced(more jsonb) returns text language sql as $f$
  select pg_temp.got(101, 'set_billable', jsonb_build_object('id', pg_temp.u(610), 'project', pg_temp.u(503), 'billable', true) || more) #>> '{}'
$f$;
select is(pg_temp.priced('{"sell": 60, "sell_gross": true}'), '{}', 'a price with the VAT in it makes it billable');
select is(pg_temp.stands(610) || ' ' || pg_temp.sales(101, 503, 'ready'), 'true 60 true 5000', 'with its choice, 50.00 before VAT');
select is(pg_temp.priced('{"sell": 60, "sell_gross": true}'), '{"replayed": true}', 'sent again it is the same request');
select is(pg_temp.priced('{"sell": 60}'), 'DKG11 {"field": "sell", "reason": "unexpected"}', 'the same number without the VAT in it is another price');

-- an app that knows no choice, and a request sent again
select is(pg_temp.time_at(101, 503, 612, 60, 50, '{}'), '{}'::jsonb, 'without the choice a price is taken');
select is(pg_temp.stands(612) || ' ' || pg_temp.sales(101, 503, 'ready'), 'true 50 false 10000', 'as one before VAT');
select ok(not (select e ? 'sell_gross' or e ? 'sell_net' from jsonb_array_elements(pg_temp.got(101, 'entries', jsonb_build_object('project', pg_temp.u(503))) -> 'entries') e
  where e ->> 'id' = pg_temp.u(612)::text), 'and its entry answers what it always answered');
select is(pg_temp.time_at(101, 503, 612, 60, 50, '{}'), '{"replayed": true}'::jsonb, 'the same request again is answered as before');
select matches(pg_temp.time_at(101, 503, 612, 60, 50, '{"sell_gross": true}') #>> '{}', '^DK', 'with another choice it is another request');
select is(pg_temp.stands(612), 'true 50 false', 'which changes nothing');

-- a customer who owes the VAT herself, and a business without VAT: nothing is taken out of the price
do $$ begin perform pg_temp.time_at(101, 504, 620, 60, 50, '{"sell_gross": true}'), pg_temp.time_at(105, 505, 621, 60, 50, '{"sell_gross": true}'); end $$;
select is(pg_temp.sales(101, 504, 'ready') || ' / ' || pg_temp.invoiced(101, 504), '5000 / 5000 5000', 'under reverse charge the sales are the invoice''s too');
select is(pg_temp.sales(105, 505, 'ready') || ' / ' || pg_temp.invoiced(105, 505), '5000 / 5000 5000', 'and in a business without VAT');

-- the rate of a member on the team stays a price before VAT
select is(pg_temp.got(101, 'add', jsonb_build_object('id', pg_temp.u(630), 'project', pg_temp.u(506), 'kind', 'Partner', 'label', 'Team', 'day', '2026-03-10', 'minutes', 1,
  'worker', pg_temp.u(201), 'sell', 50, 'sell_gross', true)) #>> '{}', 'DKG11 {"field": "sell_gross", "reason": "unexpected"}', 'a place on the team takes no such choice');

-- the records a business takes with it say it of each entry
select ok((select exists (select from jsonb_array_elements(e -> 'rows') r, jsonb_array_elements_text(e -> 'columns') with ordinality c (name, at)
    where c.name = 'sell_gross' and r -> (c.at::int - 1) = 'true')
  from jsonb_array_elements(public.export_workspace_records(pg_temp.u(101))) e where e ->> 'table' = 'project_entries'),
  'the export of the business says which prices have the VAT in them');

select * from finish();
rollback;
