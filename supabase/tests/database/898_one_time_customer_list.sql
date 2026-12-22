-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Where a one-time customer stands (1253). The customer list leaves it out unless asked, and then says it is one-time.
-- Kept by the seller, it is listed and a new order may name it, as any customer. Discarding the draft of the order that
-- made it removes it with its party; an order that was confirmed keeps it, and so does anything else that refers to it.
-- A regular customer is never removed by a discard. A seller without the right to manage the customers makes no
-- one-time customer, yet discarding a draft lets the one its order made go, and never a regular customer. Rolled back.
begin;
select plan(22);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00508980' || lpad(n::text, 4, '0'))::uuid;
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

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'onetimelist' || n || '@example.test', '', now(), now(), now() from generate_series(1, 3) n;
-- 1 the owner; 2 a coworker; 3 a seller, who issues invoices but does not manage the customers
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address)
values (pg_temp.u(101), 'One-time list 5078', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
        '{"invoicing": true, "standaloneInvoicing": true, "billingCustomers": true, "salesOrders": true, "oneTimeCustomers": true,
         "customRoles": true}',
        'vat_registered', 'FR40303265045', '30326504500014', '4 avenue de Castelnau', 'Pézenas', '34120',
        '4 avenue de Castelnau, 34120 Pézenas');
-- its first invoice waits for no answer about VAT
update public.workspaces set vat_regime_confirmed_at = now()
 where id = pg_temp.u(101);
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
values (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
       (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active', '2026-01-01'),
       (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, false, 'active', '2026-01-01');
-- the seller's right comes from a custom role, which reads only while custom roles are on (has_permission_raw)
insert into public.workspace_roles (id, workspace_id, key, permissions)
values (pg_temp.u(401), pg_temp.u(101), 'onetime_seller', array['issueInvoices', 'viewFinances']);
insert into public.workspace_role_members (workspace_id, role_id, member_id) values (pg_temp.u(101), pg_temp.u(401), pg_temp.u(203));
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, active, valid_from)
values (pg_temp.u(301), pg_temp.u(101), 'Normal 20 %', 20, 'S', true, true, '2000-01-01');
delete from public.validation_policies where workspace_id = pg_temp.u(101);

create function pg_temp.lines() returns jsonb language sql as $$
  select jsonb_build_array(jsonb_build_object('description', 'Linen apron', 'quantity', '2', 'unit_price', '24',
    'basis', 'net', 'supply', 'general', 'base_quantity', '1',
    'unit', jsonb_build_object('code', 'piece', 'label', 'pc', 'un_ece_code', 'C62')))
$$;
-- a new order, as the owner, for the customer p_c or the one-time party p_party under the request p_req
create function pg_temp.save(p_c uuid, p_party jsonb, p_req uuid) returns text language sql as $$
  select pg_temp.run_as(1, format(
    $s$select public.save_customer_order_draft_v1(%L, null, null, %L, null, null, '', '', %L::jsonb, null, %L::jsonb, %L)::text$s$,
    pg_temp.u(101), p_c, pg_temp.lines(), p_party, p_req))
$$;
-- a new one-time order for the family name p_name; answers the order
create function pg_temp.one_time(p_name text, p_req int) returns uuid language sql as $$
  select (pg_temp.save(null, jsonb_build_object('last_name', p_name), pg_temp.u(p_req))::jsonb ->> 'order_id')::uuid
$$;
create function pg_temp.subject(p_o uuid) returns uuid language sql as $$
  select subject_member_id from public.customer_orders where id = p_o
$$;
-- the family names of the list, as user n reads it with p_all, in its order
create function pg_temp.names(n int, p_all boolean) returns text language sql as $$
  select pg_temp.run_as(n, format(
    $s$select string_agg(e ->> 'last_name' || ':' || (e ->> 'one_time'), ',')
         from jsonb_array_elements(public.billing_customers_v1(%L, %L)) e$s$, pg_temp.u(101), p_all))
$$;
create function pg_temp.discard_as(n int, p_o uuid) returns text language sql as $$
  select pg_temp.run_as(n, format('select public.discard_customer_order_draft_v1(%L, %L)::text', pg_temp.u(101), p_o))
$$;
create function pg_temp.discard(p_o uuid) returns text language sql as $$
  select pg_temp.discard_as(1, p_o)
$$;
create function pg_temp.exists_member(p_m uuid) returns boolean language sql as $$
  select exists (select 1 from public.members where id = p_m) or exists (select 1 from public.billing_parties where member_id = p_m)
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;

do $setup$
begin
  perform set_config('t.regular', pg_temp.run_as(1, format(
    $s$select public.billing_customer_create_v1(%L, '{"last_name": "Arnaud"}'::jsonb)::text$s$, pg_temp.u(101))), false);
  perform set_config('o.a', pg_temp.one_time('Blanc', 901)::text, false);   -- listed, then kept
  perform set_config('o.b', pg_temp.one_time('Collin', 902)::text, false);  -- discarded as a draft
  perform set_config('o.c', pg_temp.one_time('Durand', 903)::text, false);  -- confirmed, then its amendment discarded
  perform set_config('o.d', pg_temp.one_time('Ernst', 904)::text, false);   -- a contact refers to it
  perform set_config('o.e', pg_temp.save(current_setting('t.regular')::uuid, null, null)::jsonb ->> 'order_id', false);
  perform set_config('o.f', pg_temp.one_time('Fabre', 905)::text, false);   -- discarded by the seller
  perform set_config('o.g', pg_temp.save(current_setting('t.regular')::uuid, null, null)::jsonb ->> 'order_id', false);
end $setup$;

-- ── OT-2: left out unless asked ──
select is(pg_temp.names(1, false), 'Arnaud:false', 'the list leaves the one-time customers out');
select is(pg_temp.run_as(1, format($s$select (select count(*) from jsonb_array_elements(public.billing_customers_v1(%L)))::text$s$,
  pg_temp.u(101))), '1', 'and so does a caller that sends no option, as before');
select is(pg_temp.names(1, true), 'Arnaud:false,Blanc:true,Collin:true,Durand:true,Ernst:true,Fabre:true',
  'asked, it lists them, each marked one-time');
select is(pg_temp.code(pg_temp.names(2, true)), 'DKN01', 'a coworker reads no customer list');

-- ── OT-5: kept ──
select is(pg_temp.code(pg_temp.run_as(2, format('select public.keep_one_time_customer_v1(%L, %L)::text', pg_temp.u(101),
  pg_temp.subject(current_setting('o.a')::uuid)))), 'DKN01', 'a coworker keeps no customer');
select is(pg_temp.code(pg_temp.run_as(1, format('select public.keep_one_time_customer_v1(%L, %L)::text', pg_temp.u(101),
  pg_temp.u(202)))), 'DKU04', 'a member who is no billing customer is not kept');
select is(pg_temp.run_as(1, format($s$select public.keep_one_time_customer_v1(%L, %L) ->> 'one_time'$s$, pg_temp.u(101),
  pg_temp.subject(current_setting('o.a')::uuid))), 'false', 'the owner keeps the one-time customer');
select is(pg_temp.names(1, false), 'Arnaud:false,Blanc:false', 'kept, it is listed');
select ok(pg_temp.save(pg_temp.subject(current_setting('o.a')::uuid), null, null) like '{%',
  'and a new order may name it');
select is(pg_temp.run_as(1, format($s$select public.keep_one_time_customer_v1(%L, %L) ->> 'one_time'$s$, pg_temp.u(101),
  current_setting('t.regular'))), 'false', 'keeping a regular customer answers the same');

-- ── OT-6: the discard ──
select set_config('t.b', pg_temp.subject(current_setting('o.b')::uuid)::text, false);
select is(pg_temp.code(pg_temp.discard(current_setting('o.b')::uuid)), 'ok', 'the draft of a one-time order is discarded');
select is(pg_temp.exists_member(current_setting('t.b')::uuid), false, 'its one-time customer is removed, party and all');
select set_config('t.c', pg_temp.subject(current_setting('o.c')::uuid)::text, false);
select is(pg_temp.code(pg_temp.run_as(1, format('select public.confirm_customer_order_v1(%L, %L, 1, 1)::text',
  pg_temp.u(101), current_setting('o.c')))), 'ok', 'another one-time order is confirmed');
select is(pg_temp.code(pg_temp.run_as(1, format('select public.amend_customer_order_v1(%L, %L)::text',
  pg_temp.u(101), current_setting('o.c')))), 'ok', 'and amended');
select is(pg_temp.code(pg_temp.discard(current_setting('o.c')::uuid)), 'ok', 'its amendment is discarded');
select is(pg_temp.exists_member(current_setting('t.c')::uuid), true, 'a confirmed order keeps its one-time customer');
insert into public.customer_contacts (workspace_id, member_id, name)
values (pg_temp.u(101), pg_temp.subject(current_setting('o.d')::uuid), 'Eva Ernst');
select set_config('t.d', pg_temp.subject(current_setting('o.d')::uuid)::text, false);
select is(pg_temp.code(pg_temp.discard(current_setting('o.d')::uuid)) || '|' ||
  pg_temp.exists_member(current_setting('t.d')::uuid)::text, 'ok|true',
  'a one-time customer something else refers to is kept when its draft is discarded');
select is(pg_temp.code(pg_temp.discard(current_setting('o.e')::uuid)) || '|' ||
  pg_temp.exists_member(current_setting('t.regular')::uuid)::text, 'ok|true',
  'a regular customer is never removed by a discard');


-- ── the seller's discard ──
select is(pg_temp.code(pg_temp.run_as(3, format(
  $s$select public.save_customer_order_draft_v1(%L, null, null, null, null, null, '', '', %L::jsonb, null, %L::jsonb, %L)::text$s$,
  pg_temp.u(101), pg_temp.lines(), '{"last_name": "Garnier"}', pg_temp.u(906)))), 'DKN01',
  'a seller who does not manage the customers makes no one-time customer');
select set_config('t.f', pg_temp.subject(current_setting('o.f')::uuid)::text, false);
select is(pg_temp.code(pg_temp.discard_as(3, current_setting('o.f')::uuid)) || '|' ||
  pg_temp.exists_member(current_setting('t.f')::uuid)::text, 'ok|false',
  'the seller discards a one-time draft, and the customer that draft made goes with it');
select is(pg_temp.code(pg_temp.discard_as(3, current_setting('o.g')::uuid)) || '|' ||
  pg_temp.exists_member(current_setting('t.regular')::uuid)::text, 'ok|true',
  'the seller discards the draft of a regular customer named by nothing else, and the customer stays');
select is((select count(*) from public.members where workspace_id = pg_temp.u(101) and status = 'customer')::int, 4,
  'the customers left: the regular one, the kept one, the confirmed one-time one and the contacted one');

select * from finish();
rollback;
