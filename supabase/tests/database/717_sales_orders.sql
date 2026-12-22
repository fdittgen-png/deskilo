-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4623 SO1 (1115): a sales order, as the real roles. The issuer drafts it for a billing customer, confirms it (which
-- freezes the revision with the real issuer's totals and takes an ORD- reference), amends it into a new revision and
-- cancels it with a reason; a finance reader reads and writes nothing; a coworker, a stranger and a delegated token get
-- no order at all. A confirmed revision never changes, an order that was confirmed is never deleted, a stale edit and a
-- second amendment are refused, and nothing financial exists for an order: no invoice, no ledger entry, no invoice
-- number. Rolled back.
begin;
select plan(40);

create function pg_temp.u(n int) returns uuid language sql as $$
  select ('00000000-0000-4000-8000-00004623' || lpad(n::text, 4, '0'))::uuid;
$$;
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'order' || n || '@example.test', '', now(), now(), now() from generate_series(1, 4) n;
-- 1 owner and issuer, 2 finance reader (admin holding only viewFinances), 3 coworker, 4 stranger (owner of another
-- business, whose business has the orders switched off)
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address, role_permissions)
values (pg_temp.u(101), 'Orders 4623', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
        '{"invoicing": true, "standaloneInvoicing": true, "billingCustomers": true, "salesOrders": true}',
        'vat_registered', 'FR40303265045', '30326504500014', '4 avenue de Castelnau', 'Pézenas', '34120',
        '4 avenue de Castelnau, 34120 Pézenas', '{"admin": ["viewFinances"], "member": ["makeReservations"]}'),
       (pg_temp.u(102), 'Other 4623', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(4),
        '{"invoicing": true, "standaloneInvoicing": true, "billingCustomers": true}',
        'vat_registered', 'FR40303265045', '30326504500014', '4 avenue de Castelnau', 'Pézenas', '34120',
        '4 avenue de Castelnau, 34120 Pézenas', '{}');
-- its first invoice waits for no answer about VAT
update public.workspaces set vat_regime_confirmed_at = now()
 where id in (pg_temp.u(101), pg_temp.u(102));
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
values (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
       (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, true, 'active', '2026-01-01'),
       (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, false, 'active', '2026-01-01'),
       (pg_temp.u(204), pg_temp.u(102), pg_temp.u(4), true, true, 'active', '2026-01-01');
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, active, valid_from)
values (pg_temp.u(301), pg_temp.u(101), 'Normal 20 %', 20, 'S', true, true, '2000-01-01')
on conflict do nothing;

create function pg_temp.as_user(n int, p_sql text, p_claims jsonb default '{}'::jsonb) returns text language plpgsql as $f$
declare v text;
begin
  perform set_config('request.jwt.claims',
    (json_build_object('sub', pg_temp.u(n), 'role', 'authenticated')::jsonb || p_claims)::text, true);
  execute 'set local role authenticated';
  execute p_sql into v;
  execute 'reset role';
  return coalesce(nullif(v, ''), 'ok');
exception when others then
  execute 'reset role';
  return 'ERR ' || sqlstate;
end $f$;
create function pg_temp.err(p_sql text) returns text language plpgsql as $f$
begin execute p_sql; return 'no error'; exception when others then return sqlstate; end $f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

create function pg_temp.line(p_qty text, p_price text) returns jsonb language sql as $$
  select jsonb_build_object('description', 'Linen apron', 'quantity', p_qty,
    'unit_price', p_price, 'basis', 'net', 'supply', 'general', 'base_quantity', '1',
    'unit', jsonb_build_object('code', 'piece', 'label', 'pc', 'un_ece_code', 'C62'))
$$;
-- the money an order must leave alone
create function pg_temp.books() returns text language sql as $$
  select (select count(*) from public.invoices where workspace_id = pg_temp.u(101))::text || '|' ||
         (select count(*) from public.ledger_entries where workspace_id = pg_temp.u(101))::text || '|' ||
         coalesce((select next_value::text from public.number_sequences
                    where workspace_id = pg_temp.u(101) and journal = 'invoice'), '-')
$$;
create function pg_temp.save(n int, p_order text, p_version int, p_lines jsonb, p_requested text default null)
returns text language sql as $$
  select pg_temp.as_user(n, format(
    $s$select public.save_customer_order_draft_v1(%L, %L, %s, %L, null, %L, 'Their PO 12', 'By telephone', %L::jsonb)::text$s$,
    pg_temp.u(101), p_order, coalesce(p_version::text, 'null'), current_setting('t.customer'), p_requested, p_lines::text))
$$;
create function pg_temp.oid() returns text language sql as $$ select current_setting('o.a')::jsonb ->> 'order_id' $$;
grant execute on all functions in schema pg_temp to authenticated, anon;

-- the customer: a billing customer with no account
select set_config('t.customer', pg_temp.as_user(1, format(
  $s$select public.billing_customer_create_v1(%L, '{"company": "Atelier Lumi", "street": "1 rue du Port", "postal_code": "34120", "city": "Pezenas", "country_code": "FR", "vat_id": "FR12345678901"}'::jsonb, 'business')::text$s$,
  pg_temp.u(101))), false);
select ok(current_setting('t.customer') ~ '^[0-9a-f-]{36}$', 'a billing customer with no account is the order''s customer');
select set_config('t.books', pg_temp.books(), false);

-- ── drafting ──
select set_config('o.a', pg_temp.save(1, null, null, jsonb_build_array(pg_temp.line('3', '24')), null), false);
select is(current_setting('o.a')::jsonb ->> 'revision' || '|' || (current_setting('o.a')::jsonb ->> 'version'), '1|1',
  'the issuer drafts an order: revision 1, version 1');
select is((select status || '|' || (reference like 'ORD-%') from public.customer_orders where id = pg_temp.oid()::uuid), 'draft|true',
  'it is a draft, which already carries its number from the order series (#4996)');
select is(pg_temp.save(1, pg_temp.oid(), 5, jsonb_build_array(pg_temp.line('3', '24'))), 'ERR DKQ02',
  'a stale draft version is refused');
select is(pg_temp.save(1, pg_temp.oid(), 1, jsonb_build_array(pg_temp.line('4', '24')), '2000-01-01'), 'ERR DKQ06',
  'a delivery date before the order is refused');
select set_config('o.a', pg_temp.save(1, pg_temp.oid(), 1, jsonb_build_array(pg_temp.line('4', '24'))), false);
select is(current_setting('o.a')::jsonb ->> 'version', '2', 'an edit at the version read bumps it');
select is(pg_temp.save(1, null, null, '[{"description": ""}]'::jsonb), 'ERR DKQ06',
  'an incomplete line is refused with its missing facts');
select is(pg_temp.as_user(1, format(
  $s$select public.save_customer_order_draft_v1(%L, null, null, %L, null, null, '', '', %L::jsonb)::text$s$,
  pg_temp.u(101), pg_temp.u(204), jsonb_build_array(pg_temp.line('1', '1'))::text)), 'ERR DKI01',
  'a customer that is not the business''s own is refused');

-- ── who may ──
select ok(pg_temp.save(2, null, null, jsonb_build_array(pg_temp.line('1', '1'))) like 'ERR %', 'a finance reader does not draft');
select is(pg_temp.as_user(2, format($s$select jsonb_array_length(public.customer_orders_v1(%L))::text$s$, pg_temp.u(101))), '1',
  'but reads the orders');
select is(pg_temp.as_user(3, format($s$select jsonb_array_length(public.customer_orders_v1(%L))::text$s$, pg_temp.u(101))), 'ERR DKN01',
  'a coworker reads no order');
select is(pg_temp.as_user(4, format($s$select jsonb_array_length(public.customer_orders_v1(%L))::text$s$, pg_temp.u(101))), 'ERR DKN01',
  'nor a stranger');
select is(pg_temp.as_user(3, $s$select count(*)::text from public.customer_orders$s$), '0', 'the raw tables show a coworker nothing');
select is(pg_temp.as_user(4, $s$select count(*)::text from public.customer_order_revisions$s$), '0', 'nor a stranger');
select is(pg_temp.as_user(2, $s$select count(*)::text from public.customer_orders$s$), '1', 'and a finance reader the order');
select is(pg_temp.as_user(1, $s$select count(*)::text from public.customer_orders$s$, '{"client_id": "assistant"}'::jsonb), '0',
  'a delegated token reads no row');
select is(pg_temp.as_user(1, format(
  $s$select public.save_customer_order_draft_v1(%L, null, null, %L, null, null, '', '', %L::jsonb)::text$s$,
  pg_temp.u(101), current_setting('t.customer'), jsonb_build_array(pg_temp.line('1', '1'))::text),
  '{"client_id": "assistant"}'::jsonb), 'ERR DKQ07', 'an assistant does not draft an order');
select is(pg_temp.as_user(4, format(
  $s$select public.save_customer_order_draft_v1(%L, null, null, %L, null, null, '', '', %L::jsonb)::text$s$,
  pg_temp.u(102), pg_temp.u(204), jsonb_build_array(pg_temp.line('1', '1'))::text)), 'ERR DKQ10',
  'a business with the orders switched off drafts none');
select is(pg_temp.as_user(1, format($s$insert into public.customer_orders (workspace_id, subject_member_id) values (%L, %L) returning id::text$s$,
  pg_temp.u(101), current_setting('t.customer'))), 'ERR 42501', 'no client writes an order directly: the commands do');

-- ── confirming freezes ──
select is(pg_temp.as_user(1, format($s$select public.cancel_customer_order_v1(%L, %L, 'x')::text$s$, pg_temp.u(101), pg_temp.oid())),
  'ERR DKQ03', 'a draft is discarded, never cancelled');
select set_config('c.a', pg_temp.as_user(1, format($s$select public.confirm_customer_order_v1(%L, %L, 1, 2)::text$s$,
  pg_temp.u(101), pg_temp.oid())), false);
select ok(current_setting('c.a')::jsonb ->> 'reference' like 'ORD-%', 'the first confirmation takes a reference from the order series: '
  || coalesce(current_setting('c.a')::jsonb ->> 'reference', current_setting('c.a')));
select is((select (frozen #>> '{totals,total_cents}') || '|' || status from public.customer_order_revisions
            where order_id = pg_temp.oid()::uuid), '11520|confirmed',
  '4 aprons at 24.00 net, 20 %: the real issuer froze 115.20');
select is(pg_temp.books(), current_setting('t.books'),
  'a confirmed order is no receivable: no invoice, no ledger entry, no invoice number');
select is(pg_temp.as_user(1, format($s$select (public.confirm_customer_order_v1(%L, %L, 1, 2))->>'replayed'$s$,
  pg_temp.u(101), pg_temp.oid())), 'true', 'confirming again answers the same frozen revision');
select is(pg_temp.err(format($s$update public.customer_order_revisions set notes = 'x' where order_id = %L$s$, pg_temp.oid())),
  'DKQ05', 'a confirmed revision cannot be edited in place');
select is(pg_temp.err(format($s$delete from public.customer_order_revisions where order_id = %L$s$, pg_temp.oid())),
  'DKQ05', 'nor deleted');
select is(pg_temp.err(format($s$delete from public.customer_orders where id = %L$s$, pg_temp.oid())),
  'DKQ05', 'an order that was confirmed is never deleted');
select is(pg_temp.save(1, pg_temp.oid(), 2, jsonb_build_array(pg_temp.line('5', '24'))), 'ERR DKQ03',
  'a confirmed order has no draft to edit: it is amended first');

-- ── amending ──
select set_config('a.a', pg_temp.as_user(1, format($s$select public.amend_customer_order_v1(%L, %L)::text$s$, pg_temp.u(101), pg_temp.oid())), false);
select is(current_setting('a.a')::jsonb ->> 'revision', '2', 'an amendment opens revision 2');
select is(pg_temp.as_user(1, format($s$select public.amend_customer_order_v1(%L, %L)::text$s$, pg_temp.u(101), pg_temp.oid())),
  'ERR DKQ03', 'a second amendment is refused while one is open');
select set_config('o.a', pg_temp.save(1, pg_temp.oid(), 1, jsonb_build_array(pg_temp.line('5', '24'))), false);
select set_config('c.b', pg_temp.as_user(1, format($s$select public.confirm_customer_order_v1(%L, %L, 2, 2)::text$s$,
  pg_temp.u(101), pg_temp.oid())), false);
select is(current_setting('c.b')::jsonb ->> 'reference', current_setting('c.a')::jsonb ->> 'reference',
  'the confirmed amendment keeps the order''s reference');
select is((select string_agg(revision || ':' || (superseded_at is not null), ',' order by revision)
             from public.customer_order_revisions where order_id = pg_temp.oid()::uuid), '1:true,2:false',
  'and supersedes the revision before it');
select ok(pg_temp.as_user(1, format($s$select public.amend_customer_order_v1(%L, %L)::text$s$, pg_temp.u(101), pg_temp.oid())) <> 'ok'
  and pg_temp.as_user(1, format($s$select (public.discard_customer_order_draft_v1(%L, %L))->>'discarded'$s$, pg_temp.u(101), pg_temp.oid())) = 'true',
  'an open amendment is discarded');
select is((select status from public.customer_orders where id = pg_temp.oid()::uuid), 'confirmed',
  'and the order stays confirmed at its current revision');

-- ── cancelling ──
select is(pg_temp.as_user(1, format($s$select (public.cancel_customer_order_v1(%L, %L, 'The customer changed their mind'))->>'status'$s$,
  pg_temp.u(101), pg_temp.oid())), 'cancelled', 'a confirmed order is cancelled with its reason');
select is(pg_temp.as_user(1, format($s$select public.confirm_customer_order_v1(%L, %L, 2, 2)::text$s$, pg_temp.u(101), pg_temp.oid()))::jsonb ->> 'replayed',
  'true', 'confirming its revision again only answers it');
select is(pg_temp.as_user(1, format($s$select public.amend_customer_order_v1(%L, %L)::text$s$, pg_temp.u(101), pg_temp.oid())),
  'ERR DKQ03', 'a cancelled order is not amended');

-- ── a draft is discarded whole ──
select set_config('o.b', pg_temp.save(1, null, null, jsonb_build_array(pg_temp.line('1', '24'))), false);
select is(pg_temp.as_user(1, format($s$select (public.discard_customer_order_draft_v1(%L, %L))->>'discarded'$s$,
  pg_temp.u(101), current_setting('o.b')::jsonb ->> 'order_id')), 'true', 'a draft order is discarded');
select is((select count(*)::int from public.customer_orders where id = (current_setting('o.b')::jsonb ->> 'order_id')::uuid), 0,
  'and is gone');
select is(pg_temp.books(), current_setting('t.books'), 'after it all, still no invoice, ledger entry or invoice number');

select * from finish();
rollback;
