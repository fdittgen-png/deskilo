-- SPDX-License-Identifier: AGPL-3.0-or-later
-- What a project puts on a draft is what a person would have typed there: each case invoices entries of a project and types the
-- same lines by hand, and compares the lines and the whole preview of both. Then the VAT of the days, the goods that leave
-- the stock, and what stays unpaid of an invoice that is paid in parts. Rolled back.
begin;
select plan(31);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00001395' || lpad(n::text, 4, '0'))::uuid;
$$;
create function pg_temp.got(op text, data jsonb, w int) returns text language plpgsql as $f$
declare
  sentence text;
  detail text;
begin
  return public.project_work_v1(pg_temp.u(w), op, data)::text;
exception when others then
  get stacked diagnostics sentence = message_text, detail = pg_exception_detail;
  return sqlstate || ' ' || coalesce(nullif(detail, ''), sentence);
end
$f$;
-- the numbers of the chosen entries of a project, as the app sends them
create function pg_temp.invoice(w int, p int, chosen int[]) returns text language sql as $f$
  select pg_temp.got('invoice', jsonb_build_object('project', pg_temp.u(p), 'entries', (select jsonb_agg(pg_temp.u(n)) from unnest(chosen) n)), w)
$f$;
create function pg_temp.due(p_draft uuid) returns void language sql as $f$
  update public.standalone_invoice_drafts set due_on = public.workspace_today(workspace_id) + 30 where id = p_draft
$f$;
-- a preview without the ids of its lines, which no two drafts share, and without the answer that hours are a service, which
-- moves no amount and which nobody typed
create function pg_temp.seen(p_draft uuid) returns jsonb language sql volatile as $f$
  select regexp_replace(public.preview_standalone_invoice_v1(workspace_id, id, revision)::text, '"line_id": "[^"]+"', '"line_id": ""', 'g')::jsonb
         #- '{preview,lines,0,commercial,sells}' #- '{preview,lines,1,commercial,sells}' #- '{preview,lines,2,commercial,sells}'
    from public.standalone_invoice_drafts where id = p_draft
$f$;
-- a line as the draft editor sends it
create function pg_temp.typed(description text, quantity text, price text, more jsonb default '{}') returns jsonb language sql immutable as $f$
  select jsonb_build_object('description', description, 'quantity', quantity, 'unit_price', price, 'basis', 'net', 'base_quantity', '1',
    'supply', 'general', 'unit', '{"code": "hour", "label": "h", "un_ece_code": "HUR"}'::jsonb) || more
$f$;
-- the entries of a project beside the same lines typed by hand: net, VAT and gross in minor units or what is missing, and
-- whether lines and preview agree
create function pg_temp.twin(w int, p int, chosen int[], hand jsonb) returns text language plpgsql as $f$
declare
  made public.standalone_invoice_drafts;
  by_hand uuid;
  a jsonb;
  b jsonb;
begin
  by_hand := (pg_temp.invoice(w, p, chosen)::jsonb ->> 'draft_id')::uuid;
  select * into made from public.standalone_invoice_drafts where id = by_hand;
  by_hand := (public.save_standalone_invoice_draft_v1(made.workspace_id, null, null, made.subject_member_id, made.service_date, null, '', '', hand) ->> 'draft_id')::uuid;
  perform pg_temp.due(made.id), pg_temp.due(by_hand);
  a := pg_temp.seen(made.id);
  b := pg_temp.seen(by_hand);
  return coalesce((select sum((l #>> '{commercial,amounts,net_minor}')::bigint) || ' ' || sum((l #>> '{commercial,amounts,tax_minor}')::bigint) || ' '
      || sum((l ->> 'amount_cents')::bigint) from jsonb_array_elements(a #> '{preview,lines}') l), a ->> 'missing')
    || case when a = b and (select jsonb_agg((l - 'line_id' - 'sells') || jsonb_build_object('quantity', trim_scale((l ->> 'quantity')::numeric), 'unit_price', trim_scale((l ->> 'unit_price')::numeric)) order by o)
        from jsonb_array_elements(made.lines) with ordinality t(l, o)) = (select jsonb_agg((l - 'line_id') || jsonb_build_object('quantity', trim_scale((l ->> 'quantity')::numeric),
        'unit_price', trim_scale((l ->> 'unit_price')::numeric)) order by o) from jsonb_array_elements(hand) with ordinality t(l, o)) then ' as typed' else ' DIFFERS' end;
end
$f$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'amount1395-' || n || '@example.test', '', now(), now(), now()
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
  (pg_temp.u(401), pg_temp.u(101), 'Chair', 2500, true, 'piece', 'none', true, 'none', null, 14),
  (pg_temp.u(402), pg_temp.u(101), 'Book', 2000, true, 'piece', 'none', true, 'none', pg_temp.u(302), 14);
insert into public.freelance_projects (id, workspace_id, customer, title, starts, supply, vat_rate_id)
select pg_temp.u(n), pg_temp.u(w), pg_temp.u(c), 'P', '2026-01-05', supply, pg_temp.u(rate) from (values
  (501, 101, 211, null, null), (502, 102, 212, null, null), (503, 103, 213, null, null), (504, 104, 214, null, null), (505, 105, 215, null, null),
  (506, 101, 223, 'general', null), (507, 101, 224, 'general', null), (508, 101, 223, 'property', null), (509, 101, 225, 'general', null),
  (510, 101, 211, null, 302), (511, 101, 211, null, null)) v(n, w, c, supply, rate);
insert into public.project_entries (id, workspace_id, project, kind, label, day, minutes, sell, quantity, unit, item)
select pg_temp.u(n), p.workspace_id, p.id, kind, 'W', day::date, minutes, sell, quantity, unit, pg_temp.u(item)
  from (values (601, 501, 'Time', '2026-03-10', 450, 95.00, null, null, null), (602, 501, 'Time', '2026-03-10', 50, 95.00, null, null, null),
    (603, 501, 'Time', '2026-03-10', 20, 100.00, null, null, null), (604, 501, 'Time', '2026-03-11', 20, 100.00, null, null, null), (605, 501, 'Time', '2026-03-12', 20, 100.00, null, null, null),
    (606, 504, 'Time', '2026-03-10', 50, 85.00, null, null, null), (607, 502, 'Time', '2026-03-10', 50, 9500, null, null, null), (608, 503, 'Time', '2026-03-10', 60, 12.345, null, null, null),
    (609, 505, 'Time', '2026-03-10', 60, 95.00, null, null, null), (610, 506, 'Time', '2026-03-10', 60, 95.00, null, null, null), (611, 507, 'Time', '2026-03-10', 60, 95.00, null, null, null),
    (612, 508, 'Time', '2026-03-10', 60, 95.00, null, null, null), (613, 509, 'Time', '2026-03-10', 60, 95.00, null, null, null),
    (614, 510, 'Time', '2026-03-10', 60, 95.00, null, null, null), (615, 510, 'Sale', '2026-03-11', 1, 30.00, null, null, null),
    (616, 501, 'Sale', '2026-03-12', 1, 25.00, 4, null, 401), (617, 501, 'Sale', '2026-03-12', 1, 12.00, 2.5, 'm2', null), (618, 510, 'Sale', '2026-03-12', 1, 20.00, 2, null, 402),
    (619, 501, 'Time', '2026-03-13', 450, 95.00, null, null, null)) v(n, p, kind, day, minutes, sell, quantity, unit, item)
  join public.freelance_projects p on p.id = pg_temp.u(v.p);

-- ── each amount is the one of the same draft typed by hand ──
select is(pg_temp.twin(101, 501, '{601}', jsonb_build_array(pg_temp.typed('P · W', '7.5', '95'))), '71250 14250 85500 as typed', '7.5 h at 95.00, 20 %');
select is(pg_temp.twin(101, 501, '{602}', jsonb_build_array(pg_temp.typed('P · W', '0.833333', '95'))), '7917 1583 9500 as typed', '50 minutes at 95.00');
select is(pg_temp.twin(101, 501, '{605,603,604}', (select jsonb_agg(pg_temp.typed('P · W', '0.333333', '100')) from generate_series(1, 3))), '9999 2001 12000 as typed',
  'three times 20 minutes at 100.00: the sum of the lines');
select is(pg_temp.twin(104, 504, '{606}', jsonb_build_array(pg_temp.typed('P · W', '0.833333', '85'))), '7083 1346 8429 as typed', '50 minutes at 85.00, 19 %');
select is(pg_temp.twin(102, 502, '{607}', jsonb_build_array(pg_temp.typed('P · W', '0.833333', '9500'))), '7917 0 7917 as typed', '50 minutes at 9,500 in yen');
select is(pg_temp.twin(103, 503, '{608}', jsonb_build_array(pg_temp.typed('P · W', '1', '12.345'))), '12345 0 12345 as typed', 'one hour at 12.345 in dinar');
select is(pg_temp.twin(105, 505, '{609}', jsonb_build_array(pg_temp.typed('P · W', '1', '95'))), '9500 0 9500 as typed', 'a seller not subject to VAT states none');
create function pg_temp.preview_of(n int) returns jsonb language sql volatile as $f$
  select pg_temp.seen(invoice) from public.project_entries where id = pg_temp.u(n)
$f$;
create function pg_temp.category(n int) returns text language sql volatile as $f$
  select pg_temp.preview_of(n) #>> '{preview,lines,0,vat_category}'
$f$;
select is(pg_temp.preview_of(609) #>> '{preview,parties,seller,tax_exemption_reason}', 'TVA non applicable, art. 293 B du CGI', 'with the words of the exemption');
select is(pg_temp.twin(101, 506, '{610}', jsonb_build_array(pg_temp.typed('P · W', '1', '95'))) || pg_temp.category(610), '9500 0 9500 as typedAE',
  'a customer in another EU state with a number that was checked: reverse charge');
select is(pg_temp.twin(101, 507, '{611}', jsonb_build_array(pg_temp.typed('P · W', '1', '95'))), '["vies_unverified"] as typed', 'the same without the check: the missing fact is named');
create temporary table numbers as select count(*) n from public.invoices;
select throws_ok($$select public.issue_standalone_invoice_v1(d.workspace_id, d.id, d.revision, gen_random_uuid()) from public.standalone_invoice_drafts d
  join public.project_entries e on e.invoice = d.id where e.id = pg_temp.u(611)$$, 'DKI01', null, 'and the issue is refused');
select is((select count(*) from public.invoices), (select n from numbers), 'without using a number');
select is(pg_temp.twin(101, 508, '{612}', jsonb_build_array(pg_temp.typed('P · W', '1', '95', '{"supply": "property"}'))), '9500 1900 11400 as typed',
  'the same customer, work on a building: the business''s own rate');
select is(pg_temp.twin(101, 509, '{613}', jsonb_build_array(pg_temp.typed('P · W', '1', '95'))), '["exemption_reason", "vat_treatment_unreviewed"] as typed', 'a customer outside the EU: an export waits for its review, typed or not');
select is(pg_temp.twin(101, 510, '{614,615}', jsonb_build_array(pg_temp.typed('P · W', '1', '95', jsonb_build_object('vat_rate_id', pg_temp.u(302))),
    pg_temp.typed('P · W', '1', '30', jsonb_build_object('vat_rate_id', pg_temp.u(302), 'unit', '{"code": "piece", "label": "pc", "un_ece_code": "C62"}'::jsonb)))),
  '12500 1250 13750 as typed', 'the project''s own rate stands on every line');
select is(pg_temp.got('update', jsonb_build_object('id', pg_temp.u(511), 'customer', pg_temp.u(211), 'title', 'P', 'starts', '2026-01-05', 'vat_rate_id', pg_temp.u(304)), 101),
  'DKG11 {"field": "vat_rate_id", "reason": "unknown"}', 'a rate of another business is refused');

-- ── goods leave the stock, at their own rate ──
-- goods are invoiced only to a customer whose country is said
update public.profiles set country_code = 'FR' where id = pg_temp.u(2);
select is(pg_temp.twin(101, 501, '{616,617}', jsonb_build_array(
    pg_temp.typed('P · W', '4', '25', jsonb_build_object('supply', 'goods', 'item_id', pg_temp.u(401), 'unit', '{"code": "piece", "label": "pc", "un_ece_code": "C62"}'::jsonb)),
    pg_temp.typed('P · W', '2.5', '12', '{"unit": {"code": "m2", "label": "m2", "un_ece_code": "MTK"}}'))), '13000 2600 15600 as typed', 'four chairs and 2.5 m2 at their quantity and unit');
select is(pg_temp.twin(101, 510, '{618}', jsonb_build_array(pg_temp.typed('P · W', '2', '20', jsonb_build_object('supply', 'goods', 'item_id', pg_temp.u(402),
  'vat_rate_id', pg_temp.u(302), 'unit', '{"code": "piece", "label": "pc", "un_ece_code": "C62"}'::jsonb)))), '4000 400 4400 as typed', 'an item keeps the rate of its own');
create function pg_temp.issued(n int) returns uuid language sql as $f$
  select (public.issue_standalone_invoice_v1(d.workspace_id, d.id, d.revision, gen_random_uuid()) ->> 'invoice_id')::uuid
    from public.standalone_invoice_drafts d join public.project_entries e on e.invoice = d.id where e.id = pg_temp.u(n)
$f$;
do $$ begin perform pg_temp.issued(616); end $$;
select is((select stock from public.services where id = pg_temp.u(401)), 10, 'fourteen chairs become ten');

-- ── a supplier's five units: the cost on their bill, the price on the invoice ──
insert into public.suppliers (id, workspace_id, supplier_number, name) values (pg_temp.u(701), pg_temp.u(101), '1', 'Atelier Plume');
insert into public.project_entries (id, workspace_id, project, kind, label, supplier, day, minutes, sell, cost_net, quantity) values
  (pg_temp.u(631), pg_temp.u(101), pg_temp.u(511), 'Sale', 'Lamp', pg_temp.u(701), '2026-03-10', 1, 25, 8, 5);
create function pg_temp.over(p int) returns jsonb language sql volatile as $f$
  select public.project_work_v1(pg_temp.u(101), 'overview', jsonb_build_object('project', pg_temp.u(p)))
$f$;
select ok((select o #>> '{sales,ready}' = '12500' and o ->> 'cost' = '4000' and o ->> 'margin' = '8500' from pg_temp.over(511) o), 'the overview counts the quantity');
do $$ begin perform pg_temp.invoice(101, 511, '{631}'); end $$;
select is((select (l ->> 'quantity') || ' x ' || (l ->> 'unit_price') from public.standalone_invoice_drafts d, jsonb_array_elements(d.lines) l
  where d.id = (select invoice from public.project_entries where id = pg_temp.u(631))), '5 x 25.00', 'the sales line is 125.00');
select is((select string_agg(distinct x.kind || '=' || coalesce(l ->> 'sells', '-'), ', ') from public.project_entries x
             join public.standalone_invoice_drafts d on d.id = x.invoice, jsonb_array_elements(d.lines) l
            where l ->> 'line_id' = x.invoice_line::text and x.workspace_id = pg_temp.u(101)), 'Sale=-, Time=service',
  'hours are a service, a sale without an item says nothing');
select ok((select l.net_cents = 4000 and l.quantity = 5 and l.unit = 'piece' and not exists (select from jsonb_each_text(to_jsonb(l)) f where f.value ~ '^(125|12500|25|2500)(\.0+)?$') from public.purchase_lines l
  where l.purchase_id = (select bill from public.project_entries where id = pg_temp.u(631))), 'the supplier''s line is 40.00 and names no price');

-- ── two VAT rates on the days of the work ──
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, active, valid_from) values (pg_temp.u(303), pg_temp.u(101), 'Second', 5, 'S', false, true, '2000-01-01');
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, active, valid_from, supersedes_id) values
  (pg_temp.u(305), pg_temp.u(101), 'Second', 7, 'S', false, true, '2026-04-01', pg_temp.u(303));
update public.vat_rates set valid_to = '2026-04-01' where id = pg_temp.u(303);
update public.freelance_projects set vat_rate_id = pg_temp.u(303) where id = pg_temp.u(511);
insert into public.project_entries (id, workspace_id, project, kind, label, day, minutes, sell)
select pg_temp.u(n), pg_temp.u(101), pg_temp.u(511), 'Time', 'W', day::date, 60, 95 from (values (641, '2026-03-20'), (642, '2026-03-25'), (643, '2026-04-02'), (644, '2026-04-03')) v(n, day);
select is(pg_temp.invoice(101, 511, '{641,642,643,644}'), 'DKG11 {"days": ["2026-03-20", "2026-04-02"], "field": "entries", "reason": "mixed_rates"}',
  'work before and after a new rate does not go on one invoice; the first day of each is named');
select is(pg_temp.twin(101, 511, '{641,642}', (select jsonb_agg(pg_temp.typed('P · W', '1', '95', jsonb_build_object('vat_rate_id', pg_temp.u(303)))) from generate_series(1, 2))), '19000 950 19950 as typed', 'the days before go by themselves');
select is(pg_temp.twin(101, 511, '{643,644}', (select jsonb_agg(pg_temp.typed('P · W', '1', '95', jsonb_build_object('vat_rate_id', pg_temp.u(303)))) from generate_series(1, 2))), '19000 1330 20330 as typed', 'and so do the days after');

-- ── what stays unpaid of 855.00 ──
create temporary table paid (what text primary key, id uuid);
do $$ begin
  insert into paid select 'invoice', pg_temp.issued(601);
end $$;
create function pg_temp.pay(p_cents int, p_resolution text) returns void language plpgsql as $f$
declare v_ledger uuid;
begin
  insert into public.ledger_entries (workspace_id, member_id, kind, category, amount_cents, description, period, occurred_on)
  values (pg_temp.u(101), pg_temp.u(211), 'credit', 'payment', p_cents, 'Transfer', '2026-04', '2026-04-10') returning id into v_ledger;
  perform public.match_invoice((select id from paid where what = 'invoice'), v_ledger, p_resolution, 'note');
end
$f$;
create temporary table others as select (pg_temp.over(501) ->> 'unpaid')::int - 85500 n;
create function pg_temp.left_over() returns int language sql volatile as $f$ select (pg_temp.over(501) ->> 'unpaid')::int - (select n from others) $f$;
select is(pg_temp.left_over(), 85500, 'nothing is paid yet');
do $$ begin perform pg_temp.pay(50000, 'under_accepted'); end $$;
select is(pg_temp.left_over(), 35500, 'a payment of 500.00 leaves 355.00');
do $$ begin perform pg_temp.pay(45500, 'over_credit_note'); end $$;
select is(pg_temp.left_over(), 0, 'the rest and 100.00 too much leave nothing');
select is((select sum(amount_cents)::int from public.ledger_entries where member_id = pg_temp.u(211) and kind = 'credit' and description <> 'Transfer'), 10000, 'and a credit of 100.00');
-- a reversal of the money takes the parts and the match of the invoice away
delete from public.invoice_match_payments where invoice_id = (select id from paid where what = 'invoice');
delete from public.invoice_matches where invoice_id = (select id from paid where what = 'invoice');
select is(pg_temp.left_over(), 85500, 'when the money is taken back, everything is unpaid again');

select * from finish();
rollback;
