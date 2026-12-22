-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4736 (1126): an invoice made from a sales order freezes the order's reference with the seller (BT-14), beside the
-- customer's purchase order with the buyer (BT-13). An invoice not made from an order freezes no sales order, its
-- buyer's purchase order as before. Rolled back.
begin;
select plan(5);

create function pg_temp.u(n int) returns uuid language sql as $$
  select ('00000000-0000-4000-8000-00004736' || lpad(n::text, 4, '0'))::uuid;
$$;
create function pg_temp.today() returns date language sql stable security definer as $$
  select public.workspace_today(pg_temp.u(101))
$$;
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values (pg_temp.u(1), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
        'salesorder4736@example.test', '', now(), now(), now());
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address)
values (pg_temp.u(101), 'Sales order 4736', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
        '{"invoicing": true, "standaloneInvoicing": true, "billingCustomers": true, "salesOrders": true}',
        'vat_registered', 'FR40303265045', '30326504500014', '4 avenue de Castelnau', 'Pézenas', '34120',
        '4 avenue de Castelnau, 34120 Pézenas');
-- its first invoice waits for no answer about VAT
update public.workspaces set vat_regime_confirmed_at = now()
 where id = pg_temp.u(101);
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
values (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01');
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, active, valid_from)
values (pg_temp.u(301), pg_temp.u(101), 'Normal 20 %', 20, 'S', true, true, '2000-01-01')
on conflict do nothing;

create function pg_temp.as_user(p_sql text) returns text language plpgsql as $f$
declare v text;
begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(1), 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  execute p_sql into v;
  execute 'reset role';
  return coalesce(nullif(v, ''), 'ok');
exception when others then
  execute 'reset role';
  return 'ERR ' || sqlstate;
end $f$;
create function pg_temp.line(p_qty text, p_price text) returns jsonb language sql as $$
  select jsonb_build_object('description', 'Mug', 'quantity', p_qty,
    'unit_price', p_price, 'basis', 'net', 'supply', 'general', 'base_quantity', '1',
    'unit', jsonb_build_object('code', 'piece', 'label', 'pc', 'un_ece_code', 'C62'))
$$;
create function pg_temp.parties(p_answer text) returns jsonb language sql as $$
  select parties from public.invoices where id = (p_answer::jsonb ->> 'invoice_id')::uuid
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;

do $setup$
declare v_customer text; v_o text; v_p jsonb; v_d jsonb;
begin
  v_customer := pg_temp.as_user(format(
    $s$select public.billing_customer_create_v1(%L, '{"company": "Atelier Bleu", "street": "1 rue du Port", "postal_code": "34120", "city": "Pezenas", "country_code": "FR", "vat_id": "FR12345678901"}'::jsonb, 'business')::text$s$,
    pg_temp.u(101)));
  -- a confirmed order whose customer named purchase order PO-12, invoiced
  v_o := pg_temp.as_user(format(
    $s$select public.save_customer_order_draft_v1(%L, null, null, %L, null, null, 'PO-12', 'By telephone', %L::jsonb)::text$s$,
    pg_temp.u(101), v_customer, jsonb_build_array(pg_temp.line('6', '10'))::text))::jsonb ->> 'order_id';
  perform pg_temp.as_user(format($s$select public.confirm_customer_order_v1(%L, %L, 1, 1)::text$s$, pg_temp.u(101), v_o));
  perform set_config('o.a', v_o, false);
  v_p := pg_temp.as_user(format($s$select public.prepare_order_invoice_v1(%L, %L, pg_temp.today(), pg_temp.today() + 30)::text$s$,
    pg_temp.u(101), v_o))::jsonb;
  perform set_config('i.a', pg_temp.as_user(format($s$select public.invoice_customer_order_v1(%L, %L, %s, %L)::text$s$,
    pg_temp.u(101), v_o, (v_p ->> 'draft_revision')::int, gen_random_uuid())), false);
  -- an invoice not made from an order, with purchase order PO-34
  v_d := pg_temp.as_user(format(
    $s$select public.save_standalone_invoice_draft_v1(%L, null, null, %L, pg_temp.today(), pg_temp.today() + 7, '', 'PO-34', %L::jsonb)::text$s$,
    pg_temp.u(101), v_customer, jsonb_build_array(pg_temp.line('1', '50'))::text))::jsonb;
  perform set_config('i.b', pg_temp.as_user(format(
    $s$select public.issue_standalone_invoice_v1(%L, %L, %s, gen_random_uuid())::text$s$,
    pg_temp.u(101), v_d ->> 'draft_id', v_d ->> 'revision')), false);
end $setup$;

-- the fixture: both invoices were issued (an error would show here, not as a missing key below)
select ok(current_setting('i.a') not like 'ERR %' and current_setting('i.b') not like 'ERR %',
  'the order''s invoice and a standalone invoice are issued: ' || current_setting('i.a') || ' / ' || current_setting('i.b'));

-- ── the order's invoice names the order ──
select is(pg_temp.parties(current_setting('i.a')) #>> '{seller,order}',
  (select reference from public.customer_orders where id = current_setting('o.a')::uuid),
  'the invoice of an order freezes the order''s reference with the seller (BT-14)');
select is(pg_temp.parties(current_setting('i.a')) #>> '{buyer,order}', 'PO-12',
  'and the customer''s purchase order with the buyer (BT-13)');

-- ── an invoice not made from an order ──
select ok(not (pg_temp.parties(current_setting('i.b')) -> 'seller' ? 'order'),
  'an invoice not made from an order freezes no sales order');
select is(pg_temp.parties(current_setting('i.b')) #>> '{buyer,order}', 'PO-34',
  'and its buyer''s purchase order as before');

select * from finish();
rollback;
