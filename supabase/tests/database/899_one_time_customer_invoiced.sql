-- SPDX-License-Identifier: AGPL-3.0-or-later
-- An order for a one-time customer goes the whole way as any order (1253): it is confirmed, its invoice is prepared
-- and issued once, made out to the customer the order made, and the order is invoiced. Asked again after a lost answer,
-- the invoice is the same one. The customer stays one-time, out of the list, and its invoice keeps it: a later discard
-- of anything cannot remove a customer an invoice names. Rolled back.
begin;
select plan(9);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00508990' || lpad(n::text, 4, '0'))::uuid;
$$;
create function pg_temp.today() returns date language sql stable security definer as $$
  select public.workspace_today(pg_temp.u(101))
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

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'onetimeinvoiced' || n || '@example.test', '', now(), now(), now() from generate_series(1, 1) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address)
values (pg_temp.u(101), 'One-time invoiced 5078', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
        '{"invoicing": true, "standaloneInvoicing": true, "billingCustomers": true, "salesOrders": true, "oneTimeCustomers": true}',
        'vat_registered', 'FR40303265045', '30326504500014', '4 avenue de Castelnau', 'Pézenas', '34120',
        '4 avenue de Castelnau, 34120 Pézenas');
-- its first invoice waits for no answer about VAT
update public.workspaces set vat_regime_confirmed_at = now()
 where id = pg_temp.u(101);
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
values (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01');
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, active, valid_from)
values (pg_temp.u(301), pg_temp.u(101), 'Normal 20 %', 20, 'S', true, true, '2000-01-01');
delete from public.validation_policies where workspace_id = pg_temp.u(101);

create function pg_temp.lines() returns jsonb language sql as $$
  select jsonb_build_array(jsonb_build_object('description', 'Linen apron', 'quantity', '12', 'unit_price', '24',
    'basis', 'net', 'supply', 'general', 'base_quantity', '1',
    'unit', jsonb_build_object('code', 'piece', 'label', 'pc', 'un_ece_code', 'C62')))
$$;
create function pg_temp.invoice(p_rev int, p_request uuid) returns text language sql as $$
  select pg_temp.run_as(1, format($s$select public.invoice_customer_order_v1(%L, %L, %s, %L)::text$s$,
    pg_temp.u(101), current_setting('t.order'), p_rev, p_request))
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;

do $setup$
declare v_o text;
begin
  v_o := pg_temp.run_as(1, format(
    $s$select public.save_customer_order_draft_v1(%L, null, null, null, null, null, 'PO-12', 'At the counter', %L::jsonb, null, %L::jsonb, %L)::text$s$,
    pg_temp.u(101), pg_temp.lines(),
    '{"company": "Atelier Lumi", "street": "1 rue du Port", "postal_code": "34120", "city": "Pezenas", "country_code": "FR"}',
    pg_temp.u(901)))::jsonb ->> 'order_id';
  perform set_config('t.order', v_o, false);
  perform set_config('t.member', (select subject_member_id::text from public.customer_orders where id = v_o::uuid), false);
  perform set_config('t.invoices', (select count(*)::text from public.invoices where workspace_id = pg_temp.u(101)), false);
end $setup$;

select is(pg_temp.run_as(1, format($s$select public.confirm_customer_order_v1(%L, %L, 1, 1) ->> 'replayed'$s$,
  pg_temp.u(101), current_setting('t.order'))), 'false', 'the order of a one-time customer is confirmed');
select set_config('t.prep', pg_temp.run_as(1, format(
  $s$select public.prepare_order_invoice_v1(%L, %L, pg_temp.today(), pg_temp.today() + 30)::text$s$,
  pg_temp.u(101), current_setting('t.order'))), false);
select is(current_setting('t.prep')::jsonb ->> 'accepted_total_cents', '34560',
  'its invoice is prepared against the total the order froze (12 aprons at 24.00 net, 20 % VAT)');
select set_config('t.inv', pg_temp.invoice((current_setting('t.prep')::jsonb ->> 'draft_revision')::int, pg_temp.u(902)), false);
select ok(current_setting('t.inv')::jsonb ->> 'invoice_id' is not null, 'and issued');
select is((select member_id::text from public.invoices where id = (current_setting('t.inv')::jsonb ->> 'invoice_id')::uuid),
  current_setting('t.member'), 'made out to the customer the order made');
select is(pg_temp.invoice((current_setting('t.prep')::jsonb ->> 'draft_revision')::int, pg_temp.u(902))::jsonb ->> 'invoice_id',
  current_setting('t.inv')::jsonb ->> 'invoice_id', 'a lost answer asked again answers the same invoice');
select is((select count(*)::int from public.invoices where workspace_id = pg_temp.u(101)),
  current_setting('t.invoices')::int + 1, 'one invoice was issued');
select is((select status from public.customer_orders where id = current_setting('t.order')::uuid), 'invoiced',
  'the order is invoiced');
select is((select one_time from public.members where id = current_setting('t.member')::uuid), true,
  'the customer stays one-time');
select is(public.one_time_customer_release(pg_temp.u(101), current_setting('t.member')::uuid), false,
  'a one-time customer its order and its invoice name is never removed');

select * from finish();
rollback;
