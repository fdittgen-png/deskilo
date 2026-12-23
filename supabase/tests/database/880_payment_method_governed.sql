-- SPDX-License-Identifier: AGPL-3.0-or-later
-- How money is paid is said from one governed list (1248): the methods the app has always sent to record_payment,
-- named once by payment_method_ids(). A recorded payment, a declared payment of standalone invoices, a customer's
-- usual method and an order's method each take a method of that list, or none, and refuse any other word. Who may set
-- a customer's usual method: the manager of the billing customers, in the app, while sales orders are on. Rolled back.
begin;
select plan(24);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00508800' || lpad(n::text, 4, '0'))::uuid;
$$;
create function pg_temp.run_as(n int, p_sql text, p_claims jsonb default '{}'::jsonb) returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims',
    (json_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')::jsonb || p_claims)::text, true);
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
create function pg_temp.refusal(p_answer text) returns text language sql immutable as $$
  select case when p_answer like 'ERR %' then substr(p_answer, 5) else 'ok' end
$$;
-- the state of a statement run as the test's own role, 'no error' when it passes
create function pg_temp.err(p_sql text) returns text language plpgsql as $f$
begin execute p_sql; return 'no error'; exception when others then return sqlstate; end $f$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'paymethod' || n || '@example.test', '', now(), now(), now() from generate_series(1, 4) n;
-- 1 owner and issuer; 2 a coworker; 4 the owner of another business. Business 102 has sales orders off.
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address)
values (pg_temp.u(101), 'Payment methods 5078', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
        '{"invoicing": true, "standaloneInvoicing": true, "billingCustomers": true, "salesOrders": true}',
        'vat_registered', 'FR40303265045', '30326504500014', '4 avenue de Castelnau', 'Pézenas', '34120',
        '4 avenue de Castelnau, 34120 Pézenas'),
       (pg_temp.u(102), 'No orders 5078', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(4),
        '{"invoicing": true, "standaloneInvoicing": true, "billingCustomers": true}',
        'vat_registered', 'FR40303265045', '30326504500014', '4 avenue de Castelnau', 'Pézenas', '34120',
        '4 avenue de Castelnau, 34120 Pézenas');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
values (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
       (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active', '2026-01-01'),
       (pg_temp.u(204), pg_temp.u(102), pg_temp.u(4), true, true, 'active', '2026-01-01');
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, active, valid_from)
values (pg_temp.u(301), pg_temp.u(101), 'Normal 20 %', 20, 'S', true, true, '2000-01-01');
delete from public.validation_policies where workspace_id in (pg_temp.u(101), pg_temp.u(102));

-- sets the usual method of customer p_subject of business p_ws to p_method, as user n
create function pg_temp.set_usual(n int, p_ws uuid, p_subject uuid, p_method text, p_claims jsonb default '{}'::jsonb)
returns text language sql as $$
  select pg_temp.run_as(n, format('select public.set_customer_payment_method_v1(%L, %L, %L)::text',
    p_ws, p_subject, p_method), p_claims)
$$;
create function pg_temp.usual(p_subject uuid) returns text language sql stable as $$
  select coalesce(default_payment_method, '(none)') from public.members where id = p_subject
$$;
-- a payment of 10.00 the coworker records for themselves, by method p_method
create function pg_temp.paid(p_method text) returns text language sql as $$
  select pg_temp.run_as(2, format($s$select public.record_payment(%L, %L, 1000, '', %L)::text$s$,
    pg_temp.u(101), pg_temp.u(202), p_method))
$$;
-- a new order of the customer with the header p_h, as the issuer
create function pg_temp.order_with(p_h jsonb) returns text language sql as $$
  select pg_temp.run_as(1, format(
    $s$select public.save_customer_order_draft_v1(%L, null, null, %L, null, null, '', 'Aprons', %L::jsonb, %L::jsonb)::text$s$,
    pg_temp.u(101), current_setting('pm.customer'),
    jsonb_build_array(jsonb_build_object('description', 'Linen apron', 'quantity', '2', 'unit_price', '20',
      'basis', 'net', 'supply', 'general', 'base_quantity', '1',
      'unit', jsonb_build_object('code', 'piece', 'label', 'pc', 'un_ece_code', 'C62'))), p_h))
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;

do $setup$
begin
  perform set_config('pm.customer', pg_temp.run_as(1, format(
    $s$select public.billing_customer_create_v1(%L, '{"company": "Atelier Lumi", "street": "1 rue du Port", "postal_code": "34120", "city": "Pezenas", "country_code": "FR"}'::jsonb, 'business')::text$s$,
    pg_temp.u(101))), false);
end $setup$;

-- ── the list: the methods the app sends, named once ──
select is(public.payment_method_ids(),
  array['bank_transfer', 'cash', 'paypal', 'twint', 'card', 'other', 'wero', 'lydia', 'wise', 'cheque'],
  'the governed methods are the ones the app has always sent, in the app''s own order');

-- ── record_payment takes each method of the list, none, and nothing else ──
select is((select count(*)::int from unnest(public.payment_method_ids()) m where pg_temp.code(pg_temp.paid(m)) = 'ok'), 10,
  'record_payment accepts every method of the list');
select is(pg_temp.code(pg_temp.paid('')), 'ok', 'a payment without a method (an older app''s) is accepted');
select is(pg_temp.code(pg_temp.paid(null)), 'ok', 'a payment with no method at all is accepted');
select is(pg_temp.paid('transfer'), 'ERR P0001', 'record_payment refuses a method that is not on the list');
select is(pg_temp.paid('Cash'), 'ERR P0001', 'record_payment refuses a method not written as the list writes it');

-- ── a declared payment of standalone invoices takes the same list ──
select is(pg_temp.refusal(pg_temp.run_as(1, format(
  $s$select public.record_standalone_payment_v1(%L, %L, 1000, '', 'barter', null, null, %L)::text$s$,
  pg_temp.u(101), current_setting('pm.customer'), gen_random_uuid()))), 'DKC17 {"reason": "method_unknown"}',
  'record_standalone_payment_v1 refuses a method that is not on the list, with its own reason');

-- ── a customer's usual method ──
select is((select count(*)::int from unnest(public.payment_method_ids()) m
            where pg_temp.code(pg_temp.set_usual(1, pg_temp.u(101), current_setting('pm.customer')::uuid, m)) = 'ok'), 10,
  'a customer takes every method of the list as its usual one');
select is(pg_temp.usual(current_setting('pm.customer')::uuid), 'cheque', 'the last one set is the customer''s');
select is(pg_temp.refusal(pg_temp.set_usual(1, pg_temp.u(101), current_setting('pm.customer')::uuid, 'transfer')),
  'DKQ06 payment_method', 'a customer refuses a method that is not on the list');
select is(pg_temp.usual(current_setting('pm.customer')::uuid), 'cheque', 'and keeps the one it had');
select is(pg_temp.set_usual(1, pg_temp.u(101), current_setting('pm.customer')::uuid, '')::jsonb ->> 'payment_method', null,
  'an empty method takes the customer''s usual method away');
select is(pg_temp.usual(current_setting('pm.customer')::uuid), '(none)', 'the customer has no usual method now');
select is(pg_temp.code(pg_temp.set_usual(1, pg_temp.u(101), current_setting('pm.customer')::uuid, null)), 'ok',
  'no method at all: accepted, also none');
select is(pg_temp.code(pg_temp.set_usual(2, pg_temp.u(101), current_setting('pm.customer')::uuid, 'cash')), 'DKN01',
  'a coworker sets no customer''s method');
select is(pg_temp.code(pg_temp.set_usual(1, pg_temp.u(101), current_setting('pm.customer')::uuid, 'cash',
  '{"client_id": "assistant"}')), 'DKU02', 'an assistant session sets no customer''s method');
select is(pg_temp.code(pg_temp.set_usual(1, pg_temp.u(101), pg_temp.u(204), 'cash')), 'DKU04',
  'a member of another business is no customer here');
select is(pg_temp.code(pg_temp.set_usual(4, pg_temp.u(102), pg_temp.u(204), 'cash')), 'DKQ10',
  'with sales orders off, no usual method is set');
select is(pg_temp.err(format('update public.members set default_payment_method = %L where id = %L',
  'transfer', current_setting('pm.customer'))), '23514', 'the column itself holds no method off the list');
select is((select string_agg(m, ',') from unnest(public.payment_method_ids()) m
            where pg_temp.code(pg_temp.order_with(jsonb_build_object('payment_method', m))) <> 'ok'), null,
  'an order takes every method of the list');
select is(pg_temp.refusal(pg_temp.order_with('{"payment_method": "transfer"}')), 'DKQ06 payment_method',
  'an order refuses a method that is not on the list');
select is(pg_temp.refusal(pg_temp.order_with('{"payment_method": 3}')), 'DKQ06 payment_method',
  'an order refuses a method that is no text');
select is(pg_temp.refusal(pg_temp.order_with('{"payment_method": ""}')), 'DKQ06 payment_method',
  'an order refuses an empty word: none is said as null');
select is(has_function_privilege('anon', 'public.set_customer_payment_method_v1(uuid,uuid,text)', 'execute'), false,
  'an anonymous caller sets no customer''s method');

select * from finish();
rollback;
