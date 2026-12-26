-- SPDX-License-Identifier: AGPL-3.0-or-later
-- What a person tells the project book beside the invoice itself: that a sale is goods of the business, that work is not
-- billable, that the project is closed or open again. Each refusal stands beside the same request that passes. Then what the
-- project says of an invoice that waits for its approval or was credited, and of a supplier's bill its maker hands in. Rolled back.
begin;
select plan(73);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00001396' || lpad(n::text, 4, '0'))::uuid;
$$;
create function pg_temp.act_as(n int, more jsonb default '{"aal": "aal2"}') returns void language sql as $f$
  select set_config('request.jwt.claims', (jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated') || more)::text, true);
$f$;
-- what the operation answers, or the code and the detail (without one, the sentence) of its refusal
create function pg_temp.got(op text, data jsonb) returns text language plpgsql as $f$
declare
  sentence text;
  detail text;
begin
  return public.project_work_v1(pg_temp.u(101), op, data)::text;
exception when others then
  get stacked diagnostics sentence = message_text, detail = pg_exception_detail;
  return sqlstate || ' ' || coalesce(nullif(detail, ''), sentence);
end
$f$;
create function pg_temp.refused(field text, reason text, more jsonb default '{}') returns text language sql immutable as $f$
  select 'DKG11 ' || (jsonb_build_object('field', field, 'reason', reason) || more)::text
$f$;
-- a sale of a day, one piece at 25.00 unless the case says otherwise
create function pg_temp.sale(n int, p int, more jsonb default '{}') returns text language sql as $f$
  select pg_temp.got('add', jsonb_build_object('id', pg_temp.u(n), 'project', pg_temp.u(p), 'kind', 'Sale', 'label', 'Sale ' || n,
    'day', '2026-03-10', 'minutes', 1, 'sell', 25) || more)
$f$;
create function pg_temp.time(n int, p int, more jsonb default '{}') returns text language sql as $f$
  select pg_temp.sale(n, p, '{"kind": "Time", "minutes": 60, "sell": 90}'::jsonb || more)
$f$;
create function pg_temp.item(n int) returns jsonb language sql immutable as $f$ select jsonb_build_object('item', pg_temp.u(n)) $f$;
create function pg_temp.invoice(p int, request int, chosen int[]) returns text language sql as $f$
  select pg_temp.got('invoice', jsonb_build_object('project', pg_temp.u(p), 'request_id', pg_temp.u(request),
    'entries', (select jsonb_agg(pg_temp.u(n)) from unnest(chosen) n)))
$f$;
create function pg_temp.billable(n int, p int, yes boolean) returns text language sql as $f$
  select pg_temp.got('set_billable', jsonb_build_object('project', pg_temp.u(p), 'id', pg_temp.u(n), 'billable', yes))
$f$;
-- closes or opens a project
create function pg_temp.turn(op text, p int, more jsonb default '{}') returns text language sql as $f$
  select pg_temp.got(op || '_project', jsonb_build_object('project', pg_temp.u(p)) || more)
$f$;
create function pg_temp.entry(n int) returns public.project_entries language sql stable as $f$
  select * from public.project_entries where id = pg_temp.u(n)
$f$;
create function pg_temp.project(n int) returns public.freelance_projects language sql volatile as $f$
  select * from public.freelance_projects where id = pg_temp.u(n)
$f$;
create function pg_temp.state(n int) returns text language sql volatile as $f$
  select e ->> 'state' from jsonb_array_elements(public.project_work_v1(pg_temp.u(101), 'list', '{}') -> 'entries') e where e ->> 'id' = pg_temp.u(n)::text
$f$;
create function pg_temp.over(p int) returns jsonb language sql volatile as $f$
  select public.project_work_v1(pg_temp.u(101), 'overview', jsonb_build_object('project', pg_temp.u(p)))
$f$;
-- issues the draft an entry is in: the invoice, or the refusal
create function pg_temp.issued(n int) returns text language plpgsql as $f$
declare
  detail text;
  made public.standalone_invoice_drafts;
begin
  update public.standalone_invoice_drafts set due_on = public.workspace_today(workspace_id) + 30 where id = (pg_temp.entry(n)).invoice returning * into made;
  return public.issue_standalone_invoice_v1(made.workspace_id, made.id, made.revision, gen_random_uuid()) ->> 'invoice_id';
exception when others then
  get stacked diagnostics detail = pg_exception_detail;
  return sqlstate || ' ' || detail;
end
$f$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'doors1398-' || n || '@example.test', '', now(), now(), now()
  from generate_series(1, 6) n;
-- live businesses: in one that only practises the owner passes the bill they handed in themselves
insert into public.workspaces (id, name, environment, country_code, currency_code, timezone, created_by, feature_flags, role_permissions,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address) values
  (pg_temp.u(101), 'Doors 1398', 'prod', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
   '{"invoicing": true, "standaloneInvoicing": true, "purchases": true, "services": true, "stockManagement": true, "invoiceCreditNotes": true, "validations": true}',
   '{"co_owner": ["issueInvoices", "approveExpenses"], "admin": ["viewFinances"]}', 'vat_registered', 'FR40303265045', '30326504500014',
   '4 avenue de Castelnau', 'Pézenas', '34120', '4 avenue de Castelnau, 34120 Pézenas'),
  (pg_temp.u(102), 'Doors 1398 elsewhere', 'prod', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(5), '{"standaloneInvoicing": true}', '{}', 'not_subject', '', '', '', '', '', '');
update public.workspaces set vat_regime_confirmed_at = now() where id = pg_temp.u(101);
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, co_owner, status, joined_at) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'none', 'active', '2026-01-01'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active', 'active', '2026-01-01'),
  (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, true, 'none', 'active', '2026-01-01'),
  (pg_temp.u(204), pg_temp.u(101), pg_temp.u(4), false, false, 'none', 'active', '2026-01-01'),
  (pg_temp.u(205), pg_temp.u(101), pg_temp.u(6), false, false, 'none', 'active', '2026-01-01'),
  (pg_temp.u(206), pg_temp.u(102), pg_temp.u(5), true, true, 'none', 'active', '2026-01-01');
insert into public.profiles (id, display_name, street, postal_code, city, country_code) values (pg_temp.u(6), 'Ada Payer', '1 rue Haute', '34120', 'Pézenas', 'FR')
  on conflict (id) do update set display_name = excluded.display_name, street = excluded.street, postal_code = excluded.postal_code,
    city = excluded.city, country_code = excluded.country_code;
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, active, valid_from) values
  (pg_temp.u(301), pg_temp.u(101), 'Standard', 20, 'S', true, true, '2000-01-01');
insert into public.suppliers (id, workspace_id, supplier_number, name) values (pg_temp.u(601), pg_temp.u(101), '1', 'Atelier Plume');
insert into public.freelance_projects (id, workspace_id, customer, title, starts)
select pg_temp.u(n), pg_temp.u(101), pg_temp.u(205), 'Project ' || n, '2026-01-05' from generate_series(401, 406) n;
delete from public.validation_policies where workspace_id = pg_temp.u(101);
-- a chair, also sold by the box; a shirt in two sizes and one no longer sold; what is no longer sold; what is no goods
insert into public.services (id, workspace_id, name, price_cents, active, inventory_unit, tracking, stockable, tag_mode, stock) values
  (pg_temp.u(801), pg_temp.u(101), 'Chair', 2500, true, 'piece', 'none', true, 'none', 14),
  (pg_temp.u(802), pg_temp.u(101), 'Shirt', 2000, true, 'piece', 'none', true, 'none', null),
  (pg_temp.u(803), pg_temp.u(101), 'Old chair', 2000, false, 'piece', 'none', true, 'none', null),
  (pg_temp.u(804), pg_temp.u(101), 'Coaching', 2000, true, 'piece', 'none', false, 'none', null),
  (pg_temp.u(805), pg_temp.u(102), 'Their chair', 2000, true, 'piece', 'none', true, 'none', null);
insert into public.workspace_units (workspace_id, code, label, dimension, factor_num, factor_den) values (pg_temp.u(101), 'box', 'Box', 'count', 6, 1);
insert into public.item_units (workspace_id, item_id, unit, factor_num, factor_den) values (pg_temp.u(101), pg_temp.u(801), 'box', 6, 1);
insert into public.item_variants (id, workspace_id, item_id, canonical, active) values
  (pg_temp.u(811), pg_temp.u(101), pg_temp.u(802), 'size:small', true), (pg_temp.u(812), pg_temp.u(101), pg_temp.u(802), 'size:large', true),
  (pg_temp.u(813), pg_temp.u(101), pg_temp.u(802), 'size:huge', false);
insert into public.stock_balances (workspace_id, item_id, variant_id, location_id, quantity)
select pg_temp.u(101), pg_temp.u(802), pg_temp.u(v), public.stock_place(pg_temp.u(101), 'warehouse'), q from (values (811, 10), (812, 5)) s(v, q);

-- ── a sale of goods: how many, of what, at the price of one ──
do $$ begin perform pg_temp.act_as(1); end $$;
select is(pg_temp.sale(501, 401, '{"quantity": 4}' || pg_temp.item(801)), '{}', 'four chairs are sold');
select ok((select e.quantity = 4 and e.unit = 'piece' and e.item = pg_temp.u(801) and e.variant is null and e.sell = 25 and e.billable from pg_temp.entry(501) e),
  'without a unit it is the item''s own; the price is the one that was sent');
select is(pg_temp.sale(501, 401, '{"quantity": 4}' || pg_temp.item(801)), '{"replayed": true}', 'the same request again files nothing');
select is(left(pg_temp.sale(501, 401, '{"quantity": 5}' || pg_temp.item(801)), 5), 'DKG30', 'with another quantity it is another request');
select is(pg_temp.sale(502, 401, '{"quantity": 2, "unit": "box"}' || pg_temp.item(801)), '{}', 'two boxes of them, a unit the item is sold in');
select is(pg_temp.sale(503, 401, '{"quantity": "2.5", "unit": " m2 "}'), '{}', 'a sale without an item has a quantity and a unit of its own');
select ok((select e.quantity = 2.5 and e.unit = 'm2' and e.item is null from pg_temp.entry(503) e), 'as they were typed');
select is(pg_temp.sale(504, 401), '{}', 'and one without any of them is filed as before');
select ok((select num_nonnulls(e.quantity, e.unit, e.item, e.variant) = 0 from pg_temp.entry(504) e), 'with none of them');
select is(pg_temp.over(401) #>> '{sales,ready}', '23750', 'the overview counts quantity times price: 100.00, 50.00, 62.50 and 25.00');
select is(pg_temp.sale(505, 406, jsonb_build_object('quantity', 5, 'cost_net', 8, 'supplier', pg_temp.u(601))), '{}', 'five units of a supplier at 8.00, sold at 25.00');
do $$ begin perform pg_temp.invoice(406, 900, '{505}'); end $$;
select ok((select l.net_cents = 4000 and l.quantity = 5 from public.purchase_lines l where l.purchase_id = (pg_temp.entry(505)).bill)
  and pg_temp.over(406) #>> '{sales,in_review}' = '12500', 'are 40.00 on the supplier''s bill and 125.00 on the invoice');

-- ── what cannot be sold is refused by its name ──
select is(pg_temp.sale(599, 401, more), pg_temp.refused(field, reason, detail), said) from (values
  ('{"quantity": 0}'::jsonb, 'quantity', 'not_positive', '{}'::jsonb, 'nothing sold'),
  ('{"quantity": "NaN"}', 'quantity', 'not_positive', '{}', 'a quantity that is no number'),
  ('{"quantity": 1e12}', 'quantity', 'too_large', '{}', 'more than a line of an invoice holds'),
  ('{"quantity": 0.1234567}', 'quantity', 'precision', '{"digits": 6}', 'more than six decimals'),
  ('{"unit": "a unit of more than twenty letters"}', 'unit', 'too_long', '{}', 'a unit no invoice has room for'),
  ('{"sell": null}' || pg_temp.item(801), 'sell', 'missing', '{}', 'goods without a price: the server does not fill it in'),
  (pg_temp.item(899), 'item', 'unknown', '{}', 'an item that does not exist'),
  (pg_temp.item(805), 'item', 'unknown', '{}', 'an item of another business'),
  (pg_temp.item(803), 'item', 'unknown', '{}', 'an item no longer sold'),
  (pg_temp.item(804), 'item', 'unknown', '{}', 'an item that is no goods, which no invoice could take from the stock'),
  (jsonb_build_object('variant', pg_temp.u(811)), 'item', 'missing', '{}', 'a variant of nothing'),
  (pg_temp.item(802), 'variant', 'missing', '{}', 'a shirt without its size'),
  (pg_temp.item(802) || jsonb_build_object('variant', pg_temp.u(813)), 'variant', 'unknown', '{}', 'a size no longer sold'),
  (pg_temp.item(801) || jsonb_build_object('variant', pg_temp.u(811)), 'variant', 'unknown', '{}', 'a variant of another item'),
  (pg_temp.item(801) || '{"unit": "kg"}', 'unit', 'unknown', '{}', 'chairs by the kilogram'),
  ('{"kind": "Time", "minutes": 60, "quantity": 2}', 'quantity', 'unexpected', '{}', 'time has hours, no quantity')) v(more, field, reason, detail, said);
select ok((pg_temp.entry(599)).id is null, 'none of them was filed');
do $$ begin update public.workspaces set feature_flags = feature_flags || '{"stockManagement": false}' where id = pg_temp.u(101); end $$;
select is(pg_temp.sale(599, 401, pg_temp.item(801)), pg_temp.refused('item', 'goods_off'), 'without the management of stock no item is sold');
do $$ begin update public.workspaces set feature_flags = feature_flags || '{"stockManagement": true}' where id = pg_temp.u(101); end $$;

-- ── a variant leaves its own stock ──
select is(pg_temp.sale(511, 402, '{"quantity": 2}' || pg_temp.item(802) || jsonb_build_object('variant', pg_temp.u(811))), '{}', 'two small shirts are sold');
do $$ begin perform pg_temp.invoice(402, 901, '{511}'); end $$;
select ok((select l ->> 'supply' = 'goods' and l ->> 'item_id' = pg_temp.u(802)::text and l ->> 'variant_id' = pg_temp.u(811)::text and l ->> 'quantity' = '2'
    and l #>> '{unit,code}' = 'piece' from public.standalone_invoice_drafts d, jsonb_array_elements(d.lines) l where d.id = (pg_temp.entry(511)).invoice), 'they go on the draft as goods of that size');
do $$ begin perform pg_temp.issued(511); end $$;
select is((select string_agg(trim_scale(quantity)::text, ' ' order by variant_id) from public.stock_balances where item_id = pg_temp.u(802)
  and location_id = public.stock_place(pg_temp.u(101), 'warehouse')), '8 5', 'ten small ones become eight, the large ones stay');

-- ── what the customer is not invoiced for ──
do $$ begin
  perform pg_temp.time(521, 403), pg_temp.time(522, 403), pg_temp.time(523, 403, jsonb_build_object('supplier', pg_temp.u(601), 'cost_net', 50));
  perform pg_temp.time(524, 403, '{"kind": "Event", "at_time": "2026-03-10T09:00:00+01", "sell": null}');
  perform pg_temp.invoice(403, 902, '{522}');
end $$;
select is(pg_temp.billable(523, 403, false), '{}', 'a partner''s hour is not billable');
select ok((select pg_temp.state(523) = 'not_billable' and o #>> '{sales,ready}' = '9000' and o ->> 'cost' = '5000' from pg_temp.over(403) o),
  'it is no sale any more, and its cost counts');
select is(pg_temp.billable(523, 403, false), '{"replayed": true}', 'the same again changes nothing');
select is(pg_temp.billable(523, 403, true) || pg_temp.state(523), '{}ready', 'billable again, it is ready');
select is(pg_temp.billable(522, 403, false), pg_temp.refused('id', 'not_ready', '{"state": "in_review"}'), 'work in review is decided on its draft');
select is(pg_temp.billable(522, 403, true), '{"replayed": true}', 'what it is already is answered all the same');
do $$ begin perform pg_temp.issued(522); end $$;
select is(pg_temp.billable(522, 403, false), pg_temp.refused('id', 'not_ready', '{"state": "invoiced"}'), 'work on an invoice stays billable');
select is(pg_temp.billable(524, 403, false), pg_temp.refused('id', 'not_billable_kind'), 'an event is never invoiced');
select is(pg_temp.billable(521, 403, null), pg_temp.refused('billable', 'missing'), 'neither yes nor no is no answer');

-- ── what may be taken out ──
do $$ begin perform pg_temp.billable(521, 403, false), pg_temp.billable(523, 403, false), pg_temp.got('bill', jsonb_build_object('project', pg_temp.u(403), 'id', pg_temp.u(523))); end $$;
select is(pg_temp.got('remove', jsonb_build_object('project', pg_temp.u(403), 'id', pg_temp.u(521))), '{}', 'work that is not billable is removed');
select is(pg_temp.got('remove', jsonb_build_object('project', pg_temp.u(403), 'id', pg_temp.u(523))), pg_temp.refused('op', 'invalid'), 'what stands on a supplier''s bill is not');

-- ── a project is closed when nothing is open, and opened again ──
create temporary table before as select pg_temp.time(531, 404) a, pg_temp.time(532, 404) b, pg_temp.time(533, 404) c,
  pg_temp.time(534, 404, jsonb_build_object('supplier', pg_temp.u(601), 'cost_net', 50)) d,
  pg_temp.time(535, 404, '{"kind": "Event", "at_time": "2026-03-10T09:00:00+01", "sell": null}') e;
do $$ begin perform pg_temp.invoice(404, 903, '{531}'); end $$;
select is(pg_temp.turn('close', 404), pg_temp.refused('project', 'open_work', '{"ready": 3, "in_review": 1, "awaiting": 0}'), 'a project with open work is not closed; how much there is, is said');
do $$ begin
  perform pg_temp.billable(n, 404, false) from generate_series(532, 534) n;
  perform pg_temp.issued(531);
end $$;
select is(pg_temp.turn('close', 404, jsonb_build_object('day', public.workspace_today(pg_temp.u(101)) + 1)), pg_temp.refused('day', 'in_future'), 'nor on a day to come');
select ok((pg_temp.project(404)).closed_on is null, 'it is open still');
select is(pg_temp.turn('close', 404, '{"day": "2026-05-01"}'), '{}', 'with everything invoiced or not billable it is closed');
select ok((select p.closed_on = '2026-05-01' and p.revision = 1 from pg_temp.project(404) p) and pg_temp.over(404) ->> 'closed_on' = '2026-05-01',
  'on that day; an app that is changing the project is not disturbed');
select is(pg_temp.turn('close', 404, '{"day": "2026-05-02"}') || (pg_temp.project(404)).closed_on, '{"replayed": true}2026-05-01', 'closed again, the first day stays');
select is(said, pg_temp.refused('project', 'closed'), what || ' is refused on a closed project') from (values
  (pg_temp.time(536, 404), 'new work'),
  (pg_temp.got('convert', jsonb_build_object('project', pg_temp.u(404), 'id', pg_temp.u(535), 'kind', 'Time', 'label', 'Visit', 'day', '2026-03-10', 'minutes', 60, 'sell', 90)), 'the time of an event'),
  (pg_temp.got('invoice', jsonb_build_object('project', pg_temp.u(404))), 'an invoice'),
  (pg_temp.got('bill', jsonb_build_object('project', pg_temp.u(404), 'id', pg_temp.u(534))), 'a supplier''s bill'),
  (pg_temp.billable(532, 404, true), 'work made billable')) v(said, what);
select ok((pg_temp.entry(536)).id is null and (pg_temp.entry(535)).kind = 'Event' and (pg_temp.entry(534)).bill is null and not (pg_temp.entry(532)).billable, 'and nothing was written');
select ok(pg_temp.time(533, 404) = '{"replayed": true}' and pg_temp.invoice(404, 903, '{531}')::jsonb @> '{"replayed": true}',
  'a request that was answered before the closing gets its answer again');
select is(pg_temp.turn('reopen', 404) || coalesce((pg_temp.project(404)).closed_on::text, ' open'), '{} open', 'it is opened again');
select is(pg_temp.turn('reopen', 404), '{"replayed": true}', 'once');
select is(pg_temp.time(536, 404) || pg_temp.billable(536, 404, false) || pg_temp.turn('close', 404), '{}{}{}', 'and takes work until it is closed again');
select is((pg_temp.project(404)).closed_on, public.workspace_today(pg_temp.u(101)), 'today, when no day is said');

-- ── who may ──
do $$ begin perform pg_temp.time(541, 405, jsonb_build_object('worker', pg_temp.u(204))), pg_temp.time(542, 405, jsonb_build_object('supplier', pg_temp.u(601), 'cost_net', 50)); end $$;
create function pg_temp.doors(n int, more jsonb default '{"aal": "aal2"}') returns text language sql volatile as $f$
  select pg_temp.act_as(n, more);
  select concat_ws(' ', left(pg_temp.sale(543, 405, '{"quantity": 2}' || pg_temp.item(801)), 5), left(pg_temp.billable(541, 405, false), 5),
    left(pg_temp.turn('close', 404), 5), left(pg_temp.turn('reopen', 404), 5));
$f$;
select is(pg_temp.doors(3), 'DKN01 P0001 P0001 P0001', 'who sees the finances and may not invoice is refused');
select is(pg_temp.doors(4), 'DKN01 P0001 P0001 P0001', 'so is a member who works on the project');
select is(pg_temp.doors(5), 'DKN01 P0001 P0001 P0001', 'so is the owner of another business');
select is(pg_temp.doors(1, '{"aal": "aal2", "client_id": "assistant"}'), 'DKN01 DKN01 DKN01 DKN01', 'so is an assistant');
select ok((pg_temp.entry(543)).id is null and (pg_temp.entry(541)).billable and (pg_temp.project(404)).closed_on is not null, 'none of them wrote anything');
do $$ begin perform pg_temp.act_as(2); end $$;
select is(pg_temp.billable(542, 405, false), 'DKN01 {"reason": "purchases"}', 'who may not manage purchases decides nothing about a partner''s work');
select is(pg_temp.doors(2), '{} {} {"rep {}', 'who may issue invoices may do all four');

-- ── a rule for issuing invoices, and an invoice credited whole ──
do $$ begin perform pg_temp.act_as(1); perform pg_temp.time(551, 405); perform pg_temp.invoice(405, 904, '{551}');
  insert into public.validation_policies (workspace_id, event_type, min_amount_cents) values (pg_temp.u(101), 'invoice_issue', 0); end $$;
select ok(pg_temp.issued(551) = 'DKI01 approval_required' and pg_temp.state(551) = 'in_review', 'under a rule for issuing invoices the draft waits like any other');
do $$ begin delete from public.validation_policies where workspace_id = pg_temp.u(101); end $$;
create temporary table credited as select pg_temp.issued(551)::uuid id;
select is((pg_temp.over(405) ->> 'unpaid')::int, 10800, 'without the rule it is issued, and 108.00 are unpaid');
do $$ begin perform public.issue_invoice_credit_note_v1(pg_temp.u(101), i.id, gen_random_uuid(),
  jsonb_build_array(jsonb_build_object('line_id', i.lines -> 0 #>> '{commercial,line_id}', 'quantity', '1'))) from public.invoices i join credited c on c.id = i.id; end $$;
select ok((select pg_temp.state(551) = 'invoiced' and o ->> 'on_void_invoice' = '1' and o ->> 'unpaid' = '0' and o #>> '{sales,invoiced}' = '0' from pg_temp.over(405) o),
  'credited whole, its work stays invoiced, is told apart and leaves nothing unpaid');

-- ── the supplier's bill, handed in by who made it ──
create function pg_temp.decided(n int) returns text language plpgsql as $f$
declare
  sentence text;
begin
  return public.decide_purchase_v1(pg_temp.u(101), d.id, d.revision, true, '', gen_random_uuid()) ->> 'state' from public.purchase_documents d where d.id = (pg_temp.entry(n)).bill;
exception when others then
  get stacked diagnostics sentence = message_text;
  return sentence;
end
$f$;
do $$ begin
  update public.purchase_documents set original_date = '2026-03-28', original_reference = 'S-1', due_on = '2026-04-28' where id = (pg_temp.entry(505)).bill;
  perform public.submit_purchase_v1(d.workspace_id, d.id, d.revision, gen_random_uuid()) from public.purchase_documents d where d.id = (pg_temp.entry(505)).bill;
end $$;
select ok(pg_temp.decided(505) is distinct from 'approved' and (select state = 'pending' from public.purchase_documents where id = (pg_temp.entry(505)).bill),
  'the bill of 48.00 its maker handed in waits for another person');
insert into public.setting_values (scope, workspace_id, key, value) values ('workspace', pg_temp.u(101), 'purchase.single_approval_below_units', '100');
select is(pg_temp.decided(505), 'approved', 'below the limit of 100 its maker passes it');

select * from finish();
rollback;
