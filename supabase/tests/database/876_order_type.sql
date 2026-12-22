-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Every order says what kind it is (1242): a sales order, a return order, a project order or a retail order. An order
-- written before the kind existed, a new order saved without one and an order made from a quote are sales orders. The
-- kind is sent as the header keys order_type, returns_order_id and project_id, and kept in the order's own columns,
-- never in the revision's header. It may change while the order was never confirmed and is fixed from the first
-- confirmation on, also in an amended draft. A project order names a project of the business, and only where the
-- project book is available (standalone invoicing on). The list filters by kind, and its counts follow the filter; a
-- member of another business reads nothing. Rolled back.
begin;
select plan(34);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00050782' || lpad(n::text, 4, '0'))::uuid;
$$;
-- the day of business ws: workspace_today is not the caller's to execute, so the fixture reads it as its owner
create function pg_temp.today_of(ws int) returns date language sql stable security definer as $$
  select public.workspace_today(pg_temp.u(ws))
$$;
create function pg_temp.run_as(n int, p_sql text) returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  execute 'set local role authenticated';
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics d = pg_exception_detail;
    v := 'ERR ' || sqlstate || coalesce(' ' || nullif(d, ''), '');
  end;
  execute 'reset role';
  return coalesce(v, 'null');
end $f$;
create function pg_temp.code(p_answer text) returns text language sql immutable as $$
  select case when p_answer like 'ERR %' then split_part(p_answer, ' ', 2) else 'ok' end
$$;
-- the code and the detail of a refusal, 'ok' for an answer
create function pg_temp.refusal(p_answer text) returns text language sql immutable as $$
  select case when p_answer like 'ERR %' then substr(p_answer, 5) else 'ok' end
$$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'ordertype' || n || '@example.test', '', now(), now(), now() from generate_series(1, 4) n;
-- 1 owner and issuer of the business; 3 its customer; 4 the owner of another business, with orders and a project too
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address)
values (pg_temp.u(101), 'Order type 5078', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
        '{"invoicing": true, "standaloneInvoicing": true, "customerQuotes": true, "billingCustomers": true, "salesOrders": true}',
        'vat_registered', 'FR40303265045', '30326504500014', '4 avenue de Castelnau', 'Pézenas', '34120',
        '4 avenue de Castelnau, 34120 Pézenas'),
       (pg_temp.u(102), 'Other business 5078', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(4),
        '{"invoicing": true, "standaloneInvoicing": true, "billingCustomers": true, "salesOrders": true}',
        'vat_registered', 'FR40303265045', '30326504500014', '4 avenue de Castelnau', 'Pézenas', '34120',
        '4 avenue de Castelnau, 34120 Pézenas');
-- its first invoice waits for no answer about VAT
update public.workspaces set vat_regime_confirmed_at = now()
 where id in (pg_temp.u(101), pg_temp.u(102));
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
values (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
       (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, false, 'active', '2026-01-01'),
       (pg_temp.u(204), pg_temp.u(102), pg_temp.u(4), true, true, 'active', '2026-01-01');
update public.profiles set display_name = 'Ana Martin', company = 'Martin SAS', street = '1 rue X',
       postal_code = '75001', city = 'Paris', country_code = 'FR', legal_id = '12345678900012'
 where id = pg_temp.u(3);
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, active, valid_from)
values (pg_temp.u(301), pg_temp.u(101), 'Normal 20 %', 20, 'S', true, true, '2000-01-01');
-- a project of each business
insert into public.freelance_projects (id, workspace_id, customer, title, category, starts)
values (pg_temp.u(601), pg_temp.u(101), pg_temp.u(203), 'Shop fitting', 'Works', '2026-01-01'),
       (pg_temp.u(602), pg_temp.u(102), pg_temp.u(204), 'Elsewhere', 'Works', '2026-01-01');
delete from public.validation_policies where workspace_id = pg_temp.u(101);

create function pg_temp.lines() returns jsonb language sql as $$
  select jsonb_build_array(jsonb_build_object('description', 'Linen apron', 'quantity', '2', 'unit_price', '20',
    'basis', 'net', 'supply', 'general', 'base_quantity', '1',
    'unit', jsonb_build_object('code', 'piece', 'label', 'pc', 'un_ece_code', 'C62')))
$$;
-- saves the draft of order p_o (null: a new order) at version p_v with header p_h, as the issuer
create function pg_temp.save(p_o uuid, p_v int, p_h jsonb) returns text language sql as $$
  select pg_temp.run_as(1, format(
    $s$select public.save_customer_order_draft_v1(%L, %L, %L, %L, null, null, '', 'Aprons', %L::jsonb, %L::jsonb)::text$s$,
    pg_temp.u(101), p_o, p_v, pg_temp.u(203), pg_temp.lines(), p_h))
$$;
create function pg_temp.order_of(p_answer text) returns uuid language sql immutable as $$
  select case when p_answer like '{%' then (p_answer::jsonb ->> 'order_id')::uuid end
$$;
-- the order as its reader answers it to the issuer
create function pg_temp.read(p_o uuid) returns jsonb language sql as $$
  select pg_temp.run_as(1, format('select public.customer_order_v1(%L, %L)::text', pg_temp.u(101), p_o))::jsonb
$$;
create function pg_temp.kind(p_o uuid) returns text language sql stable as $$
  select order_type from public.customer_orders where id = p_o
$$;
-- the list of business ws read by user n with the type p_type, as text
create function pg_temp.list(n int, ws int, p_type text, p_counts boolean default false) returns text language sql as $$
  select pg_temp.run_as(n, format('select public.customer_orders_v1(%L, null, %L, %L)::text', pg_temp.u(ws), p_counts, p_type))
$$;
-- an accepted quote of the business, by its owner; returns its id
create function pg_temp.quote() returns text language plpgsql as $f$
declare v_customer text; v_q text;
begin
  v_customer := pg_temp.run_as(1, format(
    $s$select public.billing_customer_create_v1(%L, '{"company": "Atelier Lumi", "street": "1 rue du Port", "postal_code": "34120", "city": "Pezenas", "country_code": "FR", "vat_id": "FR12345678901"}'::jsonb, 'business')::text$s$,
    pg_temp.u(101)));
  v_q := pg_temp.run_as(1, format(
    $s$select public.save_customer_quote_draft_v1(%L, null, null, %L, null, null, 'BUYER-1', 'PO-77', 'Back door', %L::jsonb)::text$s$,
    pg_temp.u(101), v_customer, pg_temp.lines()))::jsonb ->> 'quote_id';
  perform pg_temp.run_as(1, format($s$select public.send_customer_quote_v1(%L, %L, 1, 1)::text$s$, pg_temp.u(101), v_q));
  perform pg_temp.run_as(1, format(
    $s$select public.record_customer_quote_decision_v1(%L, %L, 1, 'accepted', pg_temp.today_of(101), 'email', 'mail')::text$s$,
    pg_temp.u(101), v_q));
  return v_q;
end $f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

-- ── T1: what was written before, and what is written without a kind, is a sales order ──
select is((select count(*)::int from public.customer_orders where order_type is distinct from 'sales'), 0,
  'every order written before reads sales');
select is((select pg_get_expr(d.adbin, d.adrelid) || '|' || a.attnotnull::text
             from pg_attribute a join pg_attrdef d on d.adrelid = a.attrelid and d.adnum = a.attnum
            where a.attrelid = 'public.customer_orders'::regclass and a.attname = 'order_type'),
          '''sales''::text|true', 'the kind is never empty and its default is sales: every existing row was filled with it');
select set_config('o.plain', pg_temp.order_of(pg_temp.save(null, null, null))::text, false);
select is(pg_temp.kind(current_setting('o.plain')::uuid), 'sales', 'a new order saved without a kind is a sales order');
select is(pg_temp.read(current_setting('o.plain')::uuid) ->> 'order_type', 'sales', 'its JSON says sales');
select is(pg_temp.read(current_setting('o.plain')::uuid) -> 'returns_order_id', 'null'::jsonb,
  'a sales order names no returned order');

-- ── T5: the kind changes before the first confirmation, never after ──
select set_config('o.a', pg_temp.order_of(pg_temp.save(null, null, '{"order_type": "retail"}'))::text, false);
select is(pg_temp.kind(current_setting('o.a')::uuid), 'retail', 'a new order saved as retail is a retail order');
select is(pg_temp.read(current_setting('o.a')::uuid) #> '{revisions,0,header}', '{"currency": "EUR"}'::jsonb,
  'the kind is the order''s column: the revision''s header keeps none of its keys, only the currency');
select is(pg_temp.code(pg_temp.save(current_setting('o.a')::uuid, 1, '{"order_type": "sales"}')), 'ok',
  'the kind changed in the first draft: accepted');
select is(pg_temp.kind(current_setting('o.a')::uuid), 'sales', 'the order is a sales order now');
select is(pg_temp.code(pg_temp.save(current_setting('o.a')::uuid, 2, '{"order_type": "retail"}')), 'ok',
  'and back to retail');
select is(pg_temp.code(pg_temp.run_as(1, format('select public.confirm_customer_order_v1(%L, %L, 1, 3)::text',
  pg_temp.u(101), current_setting('o.a')))), 'ok', 'the retail order is confirmed');
select is(pg_temp.code(pg_temp.run_as(1, format('select public.amend_customer_order_v1(%L, %L)::text',
  pg_temp.u(101), current_setting('o.a')))), 'ok', 'and amended');
select is(pg_temp.refusal(pg_temp.save(current_setting('o.a')::uuid, 1, '{"order_type": "sales"}')),
  'DKQ03 order_type', 'the kind changed after the first confirmation, in the amended draft: refused');
select is(pg_temp.code(pg_temp.save(current_setting('o.a')::uuid, 1, '{"order_type": "retail"}')), 'ok',
  'the same kind sent again: accepted');
select is(pg_temp.code(pg_temp.save(current_setting('o.a')::uuid, 2, null)), 'ok', 'a save that sends no header: accepted');
select is(pg_temp.kind(current_setting('o.a')::uuid), 'retail', 'the order keeps its kind');
select is(pg_temp.refusal(pg_temp.save(null, null, '{"order_type": "gift"}')), 'DKQ06 order_type',
  'a kind the server does not know: refused');
select is(pg_temp.refusal(pg_temp.save(null, null, jsonb_build_object('order_type', 'sales',
  'returns_order_id', current_setting('o.a')))), 'DKQ06 returns_order_id',
  'a sales order naming a returned order: refused');

-- ── T4: a project order names a project of the business ──
select is(pg_temp.refusal(pg_temp.save(null, null, '{"order_type": "project"}')), 'DKQ06 project_id',
  'a project order without its project: refused');
select is(pg_temp.refusal(pg_temp.save(null, null, '{"order_type": "project", "project_id": "x"}')), 'DKQ06 project_id',
  'a project that is no identity: refused');
select is(pg_temp.refusal(pg_temp.save(null, null, jsonb_build_object('order_type', 'project', 'project_id', pg_temp.u(602)))),
  'DKQ06 project_id', 'a project of another business: refused');
select is(pg_temp.refusal(pg_temp.save(null, null, jsonb_build_object('order_type', 'retail', 'project_id', pg_temp.u(601)))),
  'DKQ06 project_id', 'a retail order naming a project: refused');
select set_config('o.p', pg_temp.order_of(pg_temp.save(null, null,
  jsonb_build_object('order_type', 'project', 'project_id', pg_temp.u(601))))::text, false);
select is(pg_temp.kind(current_setting('o.p')::uuid), 'project', 'a project order of a project of the business: accepted');
select is((pg_temp.read(current_setting('o.p')::uuid) ->> 'project_id') || '|'
          || (pg_temp.read(current_setting('o.p')::uuid) ->> 'project_title'),
          pg_temp.u(601)::text || '|Shop fitting', 'its JSON names the project and its title');
update public.workspaces set feature_flags = feature_flags || '{"standaloneInvoicing": false}' where id = pg_temp.u(101);
select is(pg_temp.refusal(pg_temp.save(null, null, jsonb_build_object('order_type', 'project', 'project_id', pg_temp.u(601)))),
  'DKQ06 order_type', 'without the project book (standalone invoicing off) a project order: refused');
update public.workspaces set feature_flags = feature_flags || '{"standaloneInvoicing": true}' where id = pg_temp.u(101);

-- ── T6: an order made from a quote is a sales order ──
select set_config('o.q', pg_temp.run_as(1, format('select public.create_order_from_quote_v1(%L, %L)::text',
  pg_temp.u(101), pg_temp.quote()))::jsonb ->> 'order_id', false);
select is(pg_temp.kind(current_setting('o.q')::uuid), 'sales', 'the order of an accepted quote is a sales order');

-- ── T7: the list filters by kind; another business reads nothing ──
select is((select string_agg(e ->> 'order_id', ',') from jsonb_array_elements(pg_temp.list(1, 101, 'retail')::jsonb) e),
  current_setting('o.a'), 'the retail filter answers the retail order alone');
select is((select string_agg(e ->> 'order_id', ',') from jsonb_array_elements(pg_temp.list(1, 101, 'project')::jsonb) e),
  current_setting('o.p'), 'the project filter answers the project order alone');
select is((select count(*)::int from jsonb_array_elements(pg_temp.list(1, 101, 'sales')::jsonb) e
            where e ->> 'order_type' = 'sales'), 2, 'the sales filter answers the two sales orders, each saying sales');
select is(jsonb_array_length(pg_temp.list(1, 101, null)::jsonb), 4, 'no filter answers every order');
select is(pg_temp.list(1, 101, 'retail', true)::jsonb -> 'counts',
  '{"draft": 0, "confirmed": 1, "invoiced": 0, "cancelled": 0}'::jsonb, 'the counts follow the kind asked');
select is(pg_temp.refusal(pg_temp.list(1, 101, 'gift')), 'DKQ06 order_type', 'a kind the server does not know: refused');
select is(pg_temp.code(pg_temp.list(4, 101, 'retail')), 'DKN01', 'the owner of another business reads nothing here');
select is(pg_temp.list(4, 102, null), '[]', 'and its own business holds none of these orders');

select * from finish();
rollback;
