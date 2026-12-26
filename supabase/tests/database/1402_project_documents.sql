-- SPDX-License-Identifier: AGPL-3.0-or-later
-- What belongs to a project, each once: the customer's orders and their invoices, the invoices of its work, credit notes, the
-- purchase orders and the supplier's bills. The figures of the overview take the orders and their bills in, and the list adds
-- nothing up, so no document is counted twice: not an invoice beside its order, not a bill beside the entry it was made from.
-- Whoever may not manage purchases learns of none; a colleague without the project book does not move an order to a project;
-- an app of before does not take one off; a customer reads their own invoices and no name of who worked. Rolled back.
begin;
select plan(90);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00001399' || lpad(n::text, 4, '0'))::uuid;
$$;
create function pg_temp.act_as(n int, more jsonb default '{"aal": "aal2"}') returns void language sql as $f$
  select set_config('request.jwt.claims', (jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated') || more)::text, true);
$f$;
-- what the operation answers, or the code and the detail (without one, the sentence) of its refusal
create function pg_temp.got(op text, data jsonb, w int default 101) returns text language plpgsql as $f$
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
create function pg_temp.over(p int) returns jsonb language sql as $f$
  select case when got like '{%' then got::jsonb else jsonb_build_object('refused', got) end
    from pg_temp.got('overview', jsonb_build_object('project', pg_temp.u(p))) got
$f$;
create function pg_temp.docs(p int) returns jsonb language sql as $f$
  select case when got like '{%' then got::jsonb else jsonb_build_object('refused', got) end
    from pg_temp.got('documents', jsonb_build_object('project', pg_temp.u(p))) got
$f$;
-- the list in short: kind, amount before VAT, currency and state of each document, by name
create function pg_temp.short(p int) returns text language sql as $f$
  select coalesce(string_agg(s, ', ' order by s collate "C"), '') from (select concat_ws(' ', x ->> 'kind', x ->> 'net', x ->> 'currency', x ->> 'state') s
    from jsonb_array_elements(pg_temp.docs(p) -> 'documents') x) l
$f$;
create temporary table made (what text primary key, id uuid, facts jsonb);
create function pg_temp.k(p text) returns uuid language sql as $f$ select id from made where what = p $f$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'documents1402-' || n || '@example.test', '', now(), now(), now()
  from generate_series(1, 7) n;
-- 1 the owner; 2 issues invoices, manages no purchases; 3 manages purchases, has no project book; 4 a member; 5 another business;
-- 6 a customer with access to the invoices; 7 who does the work
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address) values
  (pg_temp.u(101), 'Documents 1402', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
   '{"invoicing": true, "standaloneInvoicing": true, "billingCustomers": true, "salesOrders": true, "purchases": true, "purchaseOrders": true,
     "invoiceCreditNotes": true, "services": true, "stockManagement": true, "goodsDelivery": true}',
   '{"co_owner": ["issueInvoices"], "admin": ["managePurchases"]}', 'vat_registered', 'FR40303265045', '30326504500014',
   '4 avenue de Castelnau', 'Pézenas', '34120', '4 avenue de Castelnau, 34120 Pézenas'),
  (pg_temp.u(102), 'Elsewhere 1402', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(5), '{"standaloneInvoicing": true}', '{}',
   'not_subject', '', '', '', '', '', '');
update public.workspaces set vat_regime_confirmed_at = now() where id = pg_temp.u(101);
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, co_owner, status, joined_at) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'none', 'active', '2026-01-01'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active', 'active', '2026-01-01'),
  (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, true, 'none', 'active', '2026-01-01'),
  (pg_temp.u(204), pg_temp.u(101), pg_temp.u(4), false, false, 'none', 'active', '2026-01-01'),
  (pg_temp.u(205), pg_temp.u(102), pg_temp.u(5), true, true, 'none', 'active', '2026-01-01'),
  (pg_temp.u(207), pg_temp.u(101), pg_temp.u(7), false, false, 'none', 'active', '2026-01-01');
insert into public.profiles (id, display_name) values (pg_temp.u(7), 'Wilma Werkstatt') on conflict (id) do update set display_name = excluded.display_name;
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, active, valid_from) values
  (pg_temp.u(301), pg_temp.u(101), 'Standard', 20, 'S', true, true, '2000-01-01');
insert into public.services (id, workspace_id, name, price_cents, active, inventory_unit, tracking, stockable) values
  (pg_temp.u(302), pg_temp.u(101), 'Mugs', 1000, true, 'piece', 'none', true);
insert into public.suppliers (id, workspace_id, supplier_number, name) values (pg_temp.u(601), pg_temp.u(101), '1', 'Atelier Plume');
delete from public.validation_policies where workspace_id = pg_temp.u(101);

-- ── the steps of the fixture, which have to succeed ──
create function pg_temp.lines(p_qty text, p_price text, p_goods boolean default false) returns jsonb language sql as $f$
  select jsonb_build_array(jsonb_strip_nulls(jsonb_build_object('description', 'Shelves', 'quantity', p_qty, 'unit_price', p_price, 'basis', 'net',
    'supply', case when p_goods then 'goods' else 'general' end, 'item_id', case when p_goods then pg_temp.u(302) end, 'base_quantity', '1',
    'unit', '{"code": "piece", "label": "pc", "un_ece_code": "C62"}'::jsonb)))
$f$;
create function pg_temp.order_of(p int, p_lines jsonb) returns uuid language sql as $f$
  select (public.save_customer_order_draft_v1(pg_temp.u(101), null, null, pg_temp.k('customer'), null, null, '', '', p_lines,
    jsonb_build_object('order_type', 'project', 'project_id', pg_temp.u(p))) ->> 'order_id')::uuid
$f$;
create function pg_temp.confirm(o uuid, rev int default 1) returns void language sql as $f$
  select public.confirm_customer_order_v1(pg_temp.u(101), o, rev, (select r.draft_version from public.customer_order_revisions r where r.order_id = o and r.revision = rev))
$f$;
create function pg_temp.invoice(o uuid) returns uuid language plpgsql as $f$
declare d jsonb := public.prepare_order_invoice_v1(pg_temp.u(101), o, public.workspace_today(pg_temp.u(101)), public.workspace_today(pg_temp.u(101)) + 30);
begin
  return (public.invoice_customer_order_v1(pg_temp.u(101), o, (d ->> 'draft_revision')::int, gen_random_uuid()) ->> 'invoice_id')::uuid;
end
$f$;
create function pg_temp.pay(p_invoice uuid, p_cents int, p_resolution text) returns void language plpgsql as $f$
declare v_ledger uuid;
begin
  insert into public.ledger_entries (workspace_id, member_id, kind, category, amount_cents, description, period, occurred_on)
  select workspace_id, member_id, 'credit', 'payment', p_cents, 'Transfer', '2026-04', '2026-04-10' from public.invoices where id = p_invoice returning id into v_ledger;
  perform public.match_invoice(p_invoice, v_ledger, p_resolution, 'note');
end
$f$;
create function pg_temp.credit(p_invoice uuid, p_quantity text) returns uuid language sql as $f$
  select (public.issue_invoice_credit_note_v1(pg_temp.u(101), p_invoice, gen_random_uuid(),
    jsonb_build_array(jsonb_build_object('line_id', lines -> 0 #>> '{commercial,line_id}', 'quantity', p_quantity))) ->> 'invoice_id')::uuid
    from public.invoices where id = p_invoice
$f$;
create function pg_temp.work(n int, p int, more jsonb default '{}') returns void language sql as $f$
  select public.project_work_v1(pg_temp.u(101), 'add', jsonb_build_object('id', pg_temp.u(n), 'project', pg_temp.u(p), 'kind', 'Time', 'label', 'Work ' || n,
    'day', '2026-03-10', 'minutes', 60, 'sell', 80, 'worker', pg_temp.u(207)) || more)
$f$;
-- everything open of a project on a draft, and the draft issued
create function pg_temp.issued(p int) returns uuid language plpgsql as $f$
declare d uuid := (public.project_work_v1(pg_temp.u(101), 'invoice', jsonb_build_object('project', pg_temp.u(p))) ->> 'draft_id')::uuid;
begin
  update public.standalone_invoice_drafts set due_on = public.workspace_today(workspace_id) + 30 where id = d;
  return (public.issue_standalone_invoice_v1(pg_temp.u(101), d, (select revision from public.standalone_invoice_drafts where id = d), gen_random_uuid()) ->> 'invoice_id')::uuid;
end
$f$;
create function pg_temp.asked(p_project uuid, more jsonb default '{}') returns jsonb language sql as $f$
  select jsonb_build_object('supplier_id', pg_temp.u(601), 'project_id', p_project,
    'lines', '[{"description": "Oak boards", "quantity": 2.5, "unit_price_cents": 1000}]'::jsonb) || more
$f$;
-- a purchase order as the app saves it; what the save answers, or its refusal
create function pg_temp.buy(p_payload jsonb, p_revision int default 0) returns jsonb language plpgsql as $f$
declare d text;
begin
  return public.save_purchase_order_v1(pg_temp.u(101), gen_random_uuid(), p_revision, p_payload);
exception when others then
  get stacked diagnostics d = pg_exception_detail;
  return jsonb_build_object('refused', sqlstate || ' ' || coalesce(d, ''));
end
$f$;
-- a bill or a credit note as the decision leaves it: lines of [net, tax], a null where the paper does not say it
create function pg_temp.bill(ref text, p_order uuid, p_lines jsonb, p_state text default 'approved', cur text default 'EUR', rate numeric default null,
                             credits uuid default null) returns uuid language plpgsql as $f$
declare v uuid;
begin
  insert into public.purchase_documents (workspace_id, kind, currency, supplier_id, original_reference, original_date, submitter_member_id, payer_kind,
    purchase_order_id, original_document_id)
  values (pg_temp.u(101), case when credits is null then 'bill' else 'credit_note' end, cur, pg_temp.u(601), ref, '2026-04-02', pg_temp.u(201), 'unpaid', p_order, credits)
  returning id into v;
  perform public.purchase_write_lines(pg_temp.u(101), v, (select jsonb_agg(jsonb_strip_nulls(jsonb_build_object('net_cents', l -> 0, 'tax_cents', l -> 1,
    'gross_cents', coalesce((l ->> 0)::int, 0) + coalesce((l ->> 1)::int, 0) + coalesce((l ->> 2)::int, 0), 'recognition_kind', 'operating')))
    from jsonb_array_elements(p_lines) l));
  if rate is not null then
    -- by the owner, who reads the figures: a rate one recorded oneself is a rate all the same
    insert into public.document_exchange_rates (workspace_id, document_kind, document_id, currency, functional_currency, rate, rate_date, source, recorded_by_member_id)
    values (pg_temp.u(101), 'purchase', v, cur, 'EUR', rate, '2026-04-02', 'manual', pg_temp.u(201));
  end if;
  if p_state in ('pending', 'approved', 'rejected') then update public.purchase_documents set state = 'pending' where id = v; end if;
  if p_state = 'approved' then
    update public.purchase_documents set state = 'approved', decided_by_member_id = pg_temp.u(203), decided_at = now() where id = v;
  elsif p_state in ('cancelled', 'rejected') then
    update public.purchase_documents set state = p_state where id = v;
  end if;
  return v;
end
$f$;
do $$ begin
  perform pg_temp.act_as(1);
  insert into made (what, id) values ('customer', public.billing_customer_create_v1(pg_temp.u(101),
    '{"company": "Atelier Lumi", "street": "1 rue du Port", "postal_code": "34120", "city": "Pezenas", "country_code": "FR", "vat_id": "FR12345678901"}', 'business')),
    ('neighbour', public.billing_customer_create_v1(pg_temp.u(101),
    '{"company": "Maison Voisine", "street": "2 rue du Port", "postal_code": "34120", "city": "Pezenas", "country_code": "FR", "vat_id": "FR23456789012"}', 'business'));
  perform public.project_work_v1(pg_temp.u(101), 'create', jsonb_build_object('id', pg_temp.u(n), 'title', 'Project ' || n, 'customer',
    pg_temp.k(case when n = 409 then 'neighbour' else 'customer' end), 'starts', '2026-01-05')) from generate_series(401, 412) n;
  perform pg_temp.act_as(5);
  insert into public.freelance_projects (id, workspace_id, customer, title, starts) values (pg_temp.u(499), pg_temp.u(102), pg_temp.u(205), 'Elsewhere', '2026-01-05');
  perform pg_temp.act_as(1);
end $$;

-- ── the order of 9,520.00 invoiced, no entry ──
insert into made (what, id) values ('order', pg_temp.order_of(401, pg_temp.lines('1', '9520')));
select ok((select not o ? 'orders' and o -> 'margin' = '0' from pg_temp.over(401) o), 'a draft is not ordered: no figure names it');
select is(pg_temp.short(401), 'order EUR draft', 'the list has it as a draft, without an amount that nobody confirmed');
do $$ begin perform pg_temp.confirm(pg_temp.k('order')); end $$;
select is(pg_temp.over(401) -> 'orders', '{"ordered": 952000, "invoiced": 0, "paid": 0}', 'confirmed: 9,520.00 is ordered');
insert into made (what, id) values ('invoice', pg_temp.invoice(pg_temp.k('order')));
select is((select jsonb_build_array(o -> 'orders', o -> 'sales', o -> 'unpaid', o -> 'cost', o -> 'margin') from pg_temp.over(401) o),
  '[{"ordered": 952000, "invoiced": 952000, "paid": 0}, {"planned": 0, "ready": 0, "in_review": 0, "invoiced": 0, "paid": 0}, 1142400, 0, 952000]',
  'the order of 9,520.00 invoiced, no entry: ordered and invoiced 9,520.00, once; the work stays 0, unpaid includes the VAT');
select is(pg_temp.docs(401), (select jsonb_build_object('documents', jsonb_build_array(
    jsonb_build_object('kind', 'invoice', 'id', i.id, 'number', i.number, 'day', public.workspace_today(i.workspace_id), 'net', 952000, 'currency', 'EUR',
      'state', 'unpaid', 'of', o.id),
    jsonb_build_object('kind', 'order', 'id', o.id, 'number', o.reference, 'day', public.workspace_today(i.workspace_id), 'net', 952000, 'currency', 'EUR',
      'state', 'invoiced')))
  from public.customer_orders o, public.invoices i where o.id = pg_temp.k('order') and i.id = pg_temp.k('invoice')),
  'the list: the invoice, which names its order, then the order; each once, with number, day, amount before VAT, currency and state');

-- ── the state of an invoice is the one its order says ──
create function pg_temp.states() returns text language sql as $f$
  select string_agg(x ->> 'state' || case when x ->> 'state' = public.customer_order_payment(o) ->> 'state' then '' else ' <> ' || (public.customer_order_payment(o) ->> 'state') end, ', ')
    from jsonb_array_elements(pg_temp.docs(401) -> 'documents') x, public.customer_orders o where x ->> 'kind' = 'invoice' and o.id = pg_temp.k('order')
$f$;
do $$ begin perform pg_temp.pay(pg_temp.k('invoice'), 142400, 'under_accepted'); end $$;
select is(pg_temp.states(), 'partly', 'a part of it paid');
select ok((select o -> 'unpaid' = '1000000' and o -> 'orders' -> 'paid' = '0' and o -> 'orders' -> 'invoiced' = '952000' from pg_temp.over(401) o),
  'the open amount is unpaid; nothing counts as paid before the last cent');
do $$ begin
  delete from public.invoice_match_payments where invoice_id = pg_temp.k('invoice');
  delete from public.invoice_matches where invoice_id = pg_temp.k('invoice');
  perform pg_temp.pay(pg_temp.k('invoice'), 1142400, 'exact');
end $$;
select is(pg_temp.states(), 'paid', 'paid whole');
select is((select jsonb_build_array(o -> 'orders', o -> 'unpaid', o -> 'margin') from pg_temp.over(401) o),
  '[{"ordered": 952000, "invoiced": 952000, "paid": 952000}, 0, 952000]', 'paid is a part of what was invoiced, never beside it');

-- ── credit notes, a voided invoice, a cancelled order ──
do $$ begin
  insert into made (what, id) values ('credited order', pg_temp.order_of(402, pg_temp.lines('10', '100')));
  perform pg_temp.confirm(pg_temp.k('credited order'));
  insert into made (what, id) values ('credited', pg_temp.invoice(pg_temp.k('credited order')));
  perform pg_temp.credit(pg_temp.k('credited'), '3');
end $$;
select is((select jsonb_build_array(o -> 'orders', o -> 'unpaid', o -> 'margin') from pg_temp.over(402) o),
  '[{"ordered": 100000, "invoiced": 70000, "paid": 0}, 84000, 70000]', 'a credit note of 300.00 takes off what was invoiced, not what was ordered');
select is(pg_temp.short(402), 'credit_note -30000 EUR, invoice 100000 EUR unpaid, order 100000 EUR invoiced', 'the credit note is a document of its own');
select is((select x ->> 'of' from jsonb_array_elements(pg_temp.docs(402) -> 'documents') x where x ->> 'kind' = 'credit_note'), pg_temp.k('credited')::text, 'and names its invoice');
do $$ begin perform pg_temp.credit(pg_temp.k('credited'), '7'); end $$;
select is(pg_temp.over(402) -> 'orders', '{"ordered": 100000, "invoiced": 0, "paid": 0}', 'credited whole it stands no longer, and nobody paid it');
select is(pg_temp.short(402), 'credit_note -30000 EUR, credit_note -70000 EUR, invoice 100000 EUR credited, order 100000 EUR invoiced', 'the list says credited');
do $$ begin
  insert into made (what, id) values ('void order', pg_temp.order_of(403, pg_temp.lines('1', '500'))), ('cancelled', pg_temp.order_of(403, pg_temp.lines('1', '70')));
  perform pg_temp.confirm(pg_temp.k('void order'));
  perform pg_temp.confirm(pg_temp.k('cancelled'));
  perform public.void_invoice(pg_temp.invoice(pg_temp.k('void order')));
  perform public.cancel_customer_order_v1(pg_temp.u(101), pg_temp.k('cancelled'), 'no longer wanted');
end $$;
select is((select jsonb_build_array(o -> 'orders', o -> 'unpaid', o -> 'margin') from pg_temp.over(403) o),
  '[{"ordered": 50000, "invoiced": 0, "paid": 0}, 0, 0]', 'a voided invoice is in no figure, a cancelled order neither');
select is(pg_temp.short(403), 'invoice 50000 EUR void, order 50000 EUR invoiced, order 7000 EUR cancelled', 'both stay in the list, and say so');

-- ── an order that changed, and one whose rest was closed ──
do $$ begin
  insert into made (what, id) values ('changed', pg_temp.order_of(404, pg_temp.lines('1', '100')));
  perform pg_temp.confirm(pg_temp.k('changed'));
  perform public.amend_customer_order_v1(pg_temp.u(101), pg_temp.k('changed'));
  perform public.save_customer_order_draft_v1(pg_temp.u(101), pg_temp.k('changed'), (select draft_version from public.customer_order_revisions
    where order_id = pg_temp.k('changed') and status = 'draft'), pg_temp.k('customer'), null, null, '', '', pg_temp.lines('1', '150'));
end $$;
select is(pg_temp.over(404) -> 'orders' -> 'ordered', '10000', 'a change that is not confirmed leaves the order as it was');
select is(pg_temp.short(404), 'order 10000 EUR confirmed', 'in the list too');
do $$ begin perform pg_temp.confirm(pg_temp.k('changed'), 2); end $$;
select is(pg_temp.over(404) -> 'orders' -> 'ordered', '15000', 'confirmed, the new amount counts, not both');
do $$ declare l text; begin
  insert into made (what, id) values ('closed', pg_temp.order_of(405, pg_temp.lines('8', '10', true)));
  perform pg_temp.confirm(pg_temp.k('closed'));
  perform public.stock_move_v1(pg_temp.u(101), gen_random_uuid(), jsonb_build_array(jsonb_build_object('item_id', pg_temp.u(302), 'quantity', '90',
    'from', (select id from public.stock_locations where workspace_id = pg_temp.u(101) and kind = 'supplier' order by created_datetime limit 1),
    'to', (select id from public.stock_locations where workspace_id = pg_temp.u(101) and code = 'MAIN'))), 'receipt');
  select r.lines -> 0 ->> 'line_id' into l from public.customer_order_revisions r where r.order_id = pg_temp.k('closed');
  perform public.deliver_goods_v1(pg_temp.u(101), 'order', pg_temp.k('closed'), jsonb_build_array(jsonb_build_object('line_id', l, 'quantity', '6')), gen_random_uuid());
  perform public.close_customer_order_rest_v1(pg_temp.u(101), pg_temp.k('closed'), 1, 'enough', gen_random_uuid());
end $$;
select is(pg_temp.over(405) -> 'orders' -> 'ordered', '6000', 'eight ordered at 10.00, six delivered, the rest closed: 60.00 is ordered');

-- ── a purchase order and its bill, each once ──
do $$ begin
  insert into made (what, id) values ('beside', pg_temp.order_of(406, pg_temp.lines('1', '40')));
  perform pg_temp.confirm(pg_temp.k('beside'));
  insert into made (what, facts) values ('bought', pg_temp.buy(pg_temp.asked(pg_temp.u(406))));
  update made set id = (facts ->> 'id')::uuid where what = 'bought';
end $$;
select is((select concat_ws('|', facts ->> 'project_id', facts ->> 'project_title') from made where what = 'bought'), pg_temp.u(406) || '|Project 406',
  'a purchase order is saved for a project and names it');
select is(pg_temp.short(406), 'order 4000 EUR confirmed, purchase_order 2500 EUR draft', 'the project has it, 2.5 boards at 10.00');
select ok((select o -> 'cost' = '0' and o -> 'margin' = '0' from pg_temp.over(406) o), 'ordering costs nothing yet: the bill does');
do $$ begin
  perform public.mark_purchase_order_sent_v1(pg_temp.u(101), pg_temp.k('bought'), 1, gen_random_uuid());
  insert into made (what, id) values ('bill', pg_temp.bill('AP-1', pg_temp.k('bought'), '[[2000, 400], [500, 100]]'));
  perform pg_temp.bill('AP-' || s, pg_temp.k('bought'), '[[9000, 0]]', s) from unnest(array['draft', 'rejected', 'cancelled']) s;
end $$;
select is((select jsonb_build_array(o -> 'cost', o -> 'costs_with_vat', o -> 'margin', o -> 'orders') from pg_temp.over(406) o),
  '[2500, 0, -2500, {"ordered": 4000, "invoiced": 0, "paid": 0}]', 'the bill of 25.00 before VAT is cost; a draft, a rejected and a cancelled one are not');
select is(pg_temp.short(406), 'bill 2500 EUR approved, bill 9000 EUR cancelled, bill 9000 EUR draft, bill 9000 EUR rejected, order 4000 EUR confirmed, purchase_order 2500 EUR sent',
  'the list has each of them once, with its state');
select is((select x from jsonb_array_elements(pg_temp.docs(406) -> 'documents') x where x ->> 'id' = pg_temp.k('bill')::text),
  jsonb_build_object('kind', 'bill', 'id', pg_temp.k('bill'), 'number', 'AP-1', 'day', '2026-04-02', 'net', 2500, 'currency', 'EUR', 'state', 'approved', 'of', pg_temp.k('bought')),
  'a bill has the supplier''s number and day, and names its purchase order');
do $$ begin
  perform pg_temp.bill('AP-2', pg_temp.k('bought'), '[[1000, 200]]', 'pending');
  perform pg_temp.bill('AP-1C', null, '[[500, 100]]', 'approved', 'EUR', null, pg_temp.k('bill'));
  perform pg_temp.bill('AP-1D', null, '[[700, 140]]', 'pending', 'EUR', null, pg_temp.k('bill'));
end $$;
select is(pg_temp.over(406) -> 'cost', '3000', 'a bill that waits for approval counts, a credit note takes off once it is approved');

-- ── a bill that was made from an entry, and the invoice of the work ──
do $$ begin
  perform pg_temp.work(501, 407, jsonb_build_object('supplier', pg_temp.u(601), 'cost_net', '52.50', 'worker', null));
  perform public.project_work_v1(pg_temp.u(101), 'bill', jsonb_build_object('project', pg_temp.u(407), 'id', pg_temp.u(501)));
  insert into made (what, id) values ('work order', (pg_temp.buy(pg_temp.asked(pg_temp.u(407))) ->> 'id')::uuid);
  perform public.mark_purchase_order_sent_v1(pg_temp.u(101), pg_temp.k('work order'), 1, gen_random_uuid());
end $$;
select is(pg_temp.short(407), 'bill 5250 EUR draft, purchase_order 2500 EUR sent', 'the bill of an entry belongs to the project');
do $$ begin
  perform public.link_purchase_to_order_v1(pg_temp.u(101), (select bill from public.project_entries where id = pg_temp.u(501)), pg_temp.k('work order'));
  update public.purchase_documents set state = 'pending' where id = (select bill from public.project_entries where id = pg_temp.u(501));
end $$;
select is(pg_temp.short(407), 'bill 5250 EUR pending, purchase_order 2500 EUR sent', 'once it follows a purchase order of the project too, it still stands there once');
select ok((select o -> 'cost' = '5250' and o -> 'margin' = '2750' from pg_temp.over(407) o), 'and is counted once, by its entry');
do $$ begin perform pg_temp.work(504, 407, '{"sell": 10}'); end $$;
insert into made (what, id) values ('work invoice', pg_temp.issued(407));
select is((select jsonb_build_array(o -> 'sales' -> 'invoiced', o -> 'margin', o -> 'unpaid') || case when o ? 'orders' then '["orders"]' else '[]' end::jsonb from pg_temp.over(407) o),
  '[1000, 3750, 1200]', 'the invoice of the work is in the sales, and in no figure of orders');
select is((select x - 'number' - 'day' from jsonb_array_elements(pg_temp.docs(407) -> 'documents') x where x ->> 'kind' = 'invoice'),
  jsonb_build_object('kind', 'invoice', 'id', pg_temp.k('work invoice'), 'net', 1000, 'currency', 'EUR', 'state', 'unpaid'), 'the list has it too; it follows no order');
do $$ begin
  perform pg_temp.work(502, 410);
  perform public.project_work_v1(pg_temp.u(101), 'invoice', jsonb_build_object('project', pg_temp.u(410)));
end $$;
select is(pg_temp.docs(410), '{"documents": []}', 'a draft that is not issued is no document');
do $$ declare d uuid := (select invoice from public.project_entries where id = pg_temp.u(502)); begin
  -- the line of the project was taken out for another one before the invoice was issued
  update public.standalone_invoice_drafts set due_on = public.workspace_today(workspace_id) + 30, lines = jsonb_set(lines, '{0,line_id}', to_jsonb(gen_random_uuid())) where id = d;
  perform public.issue_standalone_invoice_v1(pg_temp.u(101), d, (select revision from public.standalone_invoice_drafts where id = d), gen_random_uuid());
end $$;
select is(pg_temp.docs(410), '{"documents": []}', 'an invoice that holds no work of the project is not the project''s');

-- ── another currency, and a line that does not say its amount before VAT ──
do $$ begin
  insert into made (what, id) values ('dollars', (pg_temp.buy(pg_temp.asked(pg_temp.u(408), '{"currency": "USD"}')) ->> 'id')::uuid),
    ('gross', (pg_temp.buy(pg_temp.asked(pg_temp.u(411))) ->> 'id')::uuid);
  perform public.mark_purchase_order_sent_v1(pg_temp.u(101), pg_temp.k(o), 1, gen_random_uuid()) from unnest(array['dollars', 'gross']) o;
  perform pg_temp.bill('US-1', pg_temp.k('dollars'), '[[10000, 0]]', 'approved', 'USD', 0.9);
end $$;
select ok((select o -> 'cost' = '9000' and o -> 'margin' = '-9000' and not o ? 'in_other_currency' from pg_temp.over(408) o),
  'a bill of 100.00 dollars with its rate is 90.00 euros of cost, also for who recorded the rate');
do $$ begin perform pg_temp.bill('US-2', pg_temp.k('dollars'), '[[7000, 0]]', 'pending', 'USD'); end $$;
select ok((select o -> 'cost' = '9000' and o -> 'in_other_currency' = '1' from pg_temp.over(408) o), 'one that waits for its rate is in no sum, and counted apart');
select is(pg_temp.short(408), 'bill 10000 USD approved, bill 7000 USD pending, purchase_order 2500 USD sent', 'in the list each document keeps its currency');
do $$ begin perform pg_temp.bill('AP-3', pg_temp.k('gross'), '[[1000, 200], [null, null, 5000]]'); end $$;
select ok((select o -> 'cost' = '1000' and o -> 'costs_with_vat' = '1' and not o ? 'margin' from pg_temp.over(411) o),
  'a line without its amount before VAT stands in no sum and takes the margin away');
select is(pg_temp.short(411), 'bill EUR approved, purchase_order 2500 EUR sent', 'the list names no amount before VAT that the bill does not say');

-- ── at most 200 ──
do $$ begin
  insert into made (what, id) values ('many', (pg_temp.buy(pg_temp.asked(pg_temp.u(412))) ->> 'id')::uuid);
  perform pg_temp.bill('M-' || n, pg_temp.k('many'), '[[1, 0]]', 'draft') from generate_series(1, 203) n;
end $$;
select ok((select jsonb_array_length(d -> 'documents') = 200 and d -> 'rest' = '4' and d #>> '{documents,0,kind}' = 'purchase_order' from pg_temp.docs(412) d),
  'of 204 documents the newest 200, and how many there are besides');

-- ── who may not manage purchases ──
do $$ begin perform pg_temp.act_as(2); end $$;
select is(pg_temp.short(406), 'order 4000 EUR confirmed', 'no purchase order and no bill; the customer''s order is there');
select is((select string_agg(k, ',' order by k collate "C") from jsonb_object_keys(pg_temp.over(406)) k), 'minutes_posted,orders,sales,unpaid', 'no key about cost');
select is(pg_temp.docs(408), '{"documents": []}', 'a project that only bought has no document for them');
select ok(not pg_temp.over(408) ? 'in_other_currency', 'and no number says that there is one');
do $$ begin perform pg_temp.act_as(1); end $$;

-- ── a feature that is off ──
create function pg_temp.without(p_feature text, p int) returns jsonb language plpgsql as $f$
declare v jsonb;
begin
  update public.workspaces set feature_flags = feature_flags || jsonb_build_object(p_feature, false) where id = pg_temp.u(101);
  v := jsonb_build_object('short', pg_temp.short(p), 'over', pg_temp.over(p), 'followed', (select count(*) from jsonb_array_elements(pg_temp.docs(p) -> 'documents') x where x ? 'of'));
  update public.workspaces set feature_flags = feature_flags || jsonb_build_object(p_feature, true) where id = pg_temp.u(101);
  return v;
end
$f$;
select is((select concat_ws(' / ', v ->> 'short', v ->> 'followed', v #> '{over,cost}') from pg_temp.without('purchaseOrders', 407) v),
  'bill 5250 EUR pending, invoice 1000 EUR unpaid / 0 / 5250', 'without purchase orders the bill stays, and names none');
select is((select concat_ws(' / ', v ->> 'short', v #> '{over,cost}') from pg_temp.without('purchases', 406) v), 'order 4000 EUR confirmed / 0', 'without purchases neither is there');
select is((select v ->> 'short' || case when v -> 'over' ? 'orders' then ' orders' else '' end from pg_temp.without('salesOrders', 402) v), '', 'without sales orders no order and no invoice of one');

-- ── the project of a purchase order: kept, changed, taken off, refused ──
create function pg_temp.again(p_payload jsonb) returns jsonb language sql as $f$
  select pg_temp.buy(p_payload || jsonb_build_object('order_id', pg_temp.k('kept')), (select revision from public.purchase_orders where id = pg_temp.k('kept')))
$f$;
do $$ begin
  insert into made (what, id) values ('kept', (pg_temp.buy(pg_temp.asked(pg_temp.u(406))) ->> 'id')::uuid);
end $$;
select is(pg_temp.again(pg_temp.asked(null) - 'project_id') ->> 'project_id', pg_temp.u(406)::text, 'an app of before saves the order without a word on the project: it stays');
select is(pg_temp.again(pg_temp.asked(pg_temp.u(404))) ->> 'project_title', 'Project 404', 'it goes to another project');
select is(pg_temp.again(pg_temp.asked(pg_temp.u(499))) ->> 'refused', 'DKG11 {"field": "project_id", "reason": "unknown"}', 'a project of another business is unknown');
select is(pg_temp.again(pg_temp.asked(pg_temp.u(498))) ->> 'refused', 'DKG11 {"field": "project_id", "reason": "unknown"}', 'as is one that does not exist');
do $$ begin
  perform pg_temp.work(503, 409);
  insert into made (what, id) values ('neighbour''s', pg_temp.issued(409));
  perform public.project_work_v1(pg_temp.u(101), 'close_project', jsonb_build_object('project', pg_temp.u(409)));
end $$;
select is(pg_temp.again(pg_temp.asked(pg_temp.u(409))) ->> 'refused', 'DKG11 {"field": "project_id", "reason": "closed"}', 'a closed project takes no new order');
select is(pg_temp.buy(pg_temp.asked(pg_temp.u(409))) ->> 'refused', 'DKG11 {"field": "project_id", "reason": "closed"}', 'nor a first save');
update public.freelance_projects set closed_on = '2026-04-01' where id = pg_temp.u(404);
select is(pg_temp.again(pg_temp.asked(pg_temp.u(404), '{"note": "Before noon"}')) ->> 'project_id', pg_temp.u(404)::text, 'an order of the project is still changed after the project was closed');
do $$ begin perform pg_temp.act_as(3); end $$;
select ok(public.has_permission(pg_temp.u(101), 'managePurchases') and not public.project_book_readable_by(pg_temp.u(203)), 'a buyer who does not read the project book');
select ok((select v ->> 'project_id' = pg_temp.u(404)::text and not v ? 'project_title' from pg_temp.again(pg_temp.asked(pg_temp.u(404), '{"note": "After noon"}')) v),
  'saves the order; the answer has the project''s id and not its name');
select is(pg_temp.again(pg_temp.asked(null) - 'project_id') ->> 'project_id', pg_temp.u(404)::text, 'also without naming the project');
select is(pg_temp.again(pg_temp.asked(p)) ->> 'refused', 'DKN01 {"field": "project_id", "reason": "project_book"}', says)
  from (values (pg_temp.u(406), 'but does not move it to another project'), (null, 'nor takes it off'), (pg_temp.u(498), 'and does not learn which projects there are')) c(p, says);
select is(pg_temp.buy(pg_temp.asked(pg_temp.u(406))) ->> 'refused', 'DKN01 {"field": "project_id", "reason": "project_book"}', 'a new order for a project is refused to them');
select ok((select v ? 'id' and not v ? 'project_title' and v -> 'project_id' = 'null' from pg_temp.buy(pg_temp.asked(null)) v), 'one for no project is not');
do $$ begin perform pg_temp.act_as(1); end $$;
select is((select concat_ws('|', v ->> 'state', v -> 'project_id', v -> 'project_title') from pg_temp.again(pg_temp.asked(null)) v), 'draft|null|null', 'taken off by who reads the book');
select is(pg_temp.buy(pg_temp.asked(null) || c.wrong) ->> 'refused', c.code || ' ' || c.detail, 'a save names what is wrong: ' || c.detail)
  from (values ('{"supplier_id": null}'::jsonb, 'DKG11', '{"field": "supplier_id", "reason": "unknown"}'), ('{"currency": "euro"}', 'DKG11', '{"field": "currency", "reason": "unknown"}'),
    ('{"recipient_email": "nobody"}', 'DKG11', '{"field": "recipient_email", "reason": "invalid"}'), ('{"lines": []}', 'DKG11', '{"field": "lines", "reason": "count"}'),
    ('{"lines": [{"description": "Oak", "quantity": 1, "unit_price_cents": 1}, {"quantity": 1, "unit_price_cents": 1}]}', 'DKG11', '{"field": "lines[1].description", "reason": "missing"}'),
    ('{"lines": [{"description": "Oak", "quantity": 0, "unit_price_cents": 1}]}', 'DKG11', '{"field": "lines[0].quantity", "reason": "invalid"}'),
    ('{"lines": [{"description": "Oak", "quantity": 1}]}', 'DKG11', '{"field": "lines[0].unit_price_cents", "reason": "missing"}'),
    (jsonb_build_object('order_id', pg_temp.u(498)), 'DKG11', '{"field": "order_id", "reason": "unknown"}'),
    (jsonb_build_object('order_id', pg_temp.k('bought')), 'DKG32', '{"state": "sent", "reason": "not_draft"}')) c(wrong, code, detail);

-- ── who is refused the list ──
select is(pg_temp.got('documents', jsonb_build_object('project', pg_temp.u(498))), 'DKG11 {"field": "project", "reason": "unknown"}', 'a project that is not there');
do $$ begin perform pg_temp.act_as(3); end $$;
select is(pg_temp.docs(406), '{"refused": "P0001 admins may not issue invoices here"}', 'refused to a buyer who does not read the project book');
do $$ begin perform pg_temp.act_as(4); end $$;
select is(pg_temp.docs(406), '{"refused": "P0001 admins may not issue invoices here"}', 'refused to a member');
do $$ begin perform pg_temp.act_as(5); end $$;
select is(pg_temp.docs(406), '{"refused": "P0001 not a member"}', 'refused to another business');
select is(pg_temp.got('documents', jsonb_build_object('project', pg_temp.u(406)), 102), 'DKG11 {"field": "project", "reason": "unknown"}', 'which finds no such project under its own name');
do $$ begin perform pg_temp.act_as(1, '{"client_id": "assistant"}'); end $$;
select is(pg_temp.docs(406), '{"refused": "DKN01 not allowed"}', 'refused to an assistant, who reads no order and no bill elsewhere either');
select ok((select not o ? 'orders' and o -> 'cost' = '0' from pg_temp.over(406) o), 'and whose overview is the one of the work');
select ok((select bool_and(not has_function_privilege(r, 'public.project_documents(uuid, uuid)', 'execute')) from unnest(array['anon', 'authenticated']) r),
  'no client asks past the door of the book');

-- ── the customer's own reading ──
insert into public.billing_access_grants (workspace_id, financial_subject_id, request_id, inviter_user_id, principal_user_id, accepted_at)
values (pg_temp.u(101), pg_temp.k('customer'), gen_random_uuid(), pg_temp.u(1), pg_temp.u(6), now());
create function pg_temp.reads(n int, p_sql text) returns text language plpgsql as $f$
declare v text;
begin
  perform pg_temp.act_as(n);
  set local role authenticated;
  begin
    execute p_sql into v;
  exception when insufficient_privilege then v := 'denied';
  end;
  reset role;
  return v;
end
$f$;
create temporary table seen as select n, pg_temp.reads(n, 'select coalesce(jsonb_object_agg(i.id, to_jsonb(i)), ''{}'')::text from public.invoices i')::jsonb rows from (values (1), (6)) r(n);
select ok((select rows ? pg_temp.k('work invoice')::text and rows ? pg_temp.k('neighbour''s')::text from seen where n = 1), 'the owner reads the invoices of both customers');
select ok((select rows ? pg_temp.k('work invoice')::text and not rows ? pg_temp.k('neighbour''s')::text from seen where n = 6), 'a customer their own only');
select ok((select r.rows::text not like '%Wilma%' and r.rows::text not like '%' || pg_temp.u(207) || '%' from seen r where n = 6)
  and exists (select from public.project_entries where id = pg_temp.u(504) and worker = pg_temp.u(207)), 'and no name of who worked, whom the entry names');
select is(pg_temp.reads(6, format('select count(*)::text from public.%I', t)), says, 'a customer reads nothing in ' || t)
  from (values ('freelance_projects', 'denied'), ('project_entries', 'denied'), ('purchase_orders', '0'), ('purchase_documents', '0')) c(t, says);
do $$ begin perform pg_temp.act_as(6); end $$;
select is(pg_temp.docs(407), '{"refused": "P0001 not a member"}', 'the list of the project is not theirs');

-- ── orders and invoices of before the business changed its currency ──
do $$ begin perform pg_temp.act_as(1); end $$;
-- a business that issued keeps its currency today; orders of before that rule are read all the same
set local session_replication_role = replica;
update public.workspaces set currency_code = 'CHF' where id = pg_temp.u(101);
set local session_replication_role = origin;
select ok((select not o ? 'orders' and o -> 'in_other_currency' = '2' and o -> 'unpaid' = '0' and o -> 'margin' = '0' from pg_temp.over(401) o),
  'the order and its invoice are in no sum, and counted apart');
select is(pg_temp.short(401), 'invoice 952000 EUR paid, order 952000 EUR invoiced', 'the list says them in their own currency');

select * from finish();
rollback;
