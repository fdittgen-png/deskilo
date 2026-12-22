-- SPDX-License-Identifier: AGPL-3.0-or-later
-- An order says how it will be paid (1248): the header key `payment_method`. A new order takes its customer's usual
-- method unless the issuer names one (or names none); an order made from a quote takes it too. A save that sends no
-- header keeps it, a method sent replaces it and a method sent as null takes it away. The confirmation freezes it with
-- the header: the customer's usual method changed afterwards moves no order, and an amendment carries it. The invoice
-- draft of the order takes the method, the invoice copies it, and the order keeps saying it. Rolled back.
begin;
select plan(21);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00508810' || lpad(n::text, 4, '0'))::uuid;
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
create function pg_temp.today() returns date language sql stable security definer as $$
  select public.workspace_today(pg_temp.u(101))
$$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'ordermethod' || n || '@example.test', '', now(), now(), now() from generate_series(1, 1) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address)
values (pg_temp.u(101), 'Order method 5078', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
        '{"invoicing": true, "standaloneInvoicing": true, "billingCustomers": true, "customerQuotes": true, "salesOrders": true}',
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
-- saves the draft of order p_o (null: a new order of customer p_c) at version p_v with header p_h, as the issuer
create function pg_temp.save(p_c text, p_o uuid, p_v int, p_h jsonb) returns text language sql as $$
  select pg_temp.run_as(1, format(
    $s$select public.save_customer_order_draft_v1(%L, %L, %L, %L, null, null, 'PO-12', 'Aprons', %L::jsonb, %L::jsonb)::text$s$,
    pg_temp.u(101), p_o, p_v, current_setting(p_c), pg_temp.lines(), p_h))
$$;
create function pg_temp.order_of(p_answer text) returns uuid language sql immutable as $$
  select case when p_answer like '{%' then (p_answer::jsonb ->> 'order_id')::uuid end
$$;
-- the method revision p_rev of order p_o states in its header, as stored; '(none)' when it states none
create function pg_temp.method(p_o uuid, p_rev int) returns text language sql as $$
  select coalesce(header ->> 'payment_method', '(none)') from public.customer_order_revisions
   where order_id = p_o and revision = p_rev
$$;
create function pg_temp.read(p_o uuid) returns jsonb language sql as $$
  select pg_temp.run_as(1, format('select public.customer_order_v1(%L, %L)::text', pg_temp.u(101), p_o))::jsonb
$$;
create function pg_temp.set_usual(p_c text, p_method text) returns text language sql as $$
  select pg_temp.run_as(1, format('select public.set_customer_payment_method_v1(%L, %L, %L)::text',
    pg_temp.u(101), current_setting(p_c), p_method))
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;

do $setup$
declare v_q text;
begin
  -- customer a pays by transfer as a rule; customer b has no usual method
  perform set_config('pm.a', pg_temp.run_as(1, format(
    $s$select public.billing_customer_create_v1(%L, '{"company": "Atelier Lumi", "street": "1 rue du Port", "postal_code": "34120", "city": "Pezenas", "country_code": "FR", "vat_id": "FR12345678901"}'::jsonb, 'business')::text$s$,
    pg_temp.u(101))), false);
  perform set_config('pm.b', pg_temp.run_as(1, format(
    $s$select public.billing_customer_create_v1(%L, '{"company": "Maison Bleue", "street": "2 rue du Port", "postal_code": "34120", "city": "Pezenas", "country_code": "FR"}'::jsonb, 'business')::text$s$,
    pg_temp.u(101))), false);
  perform pg_temp.set_usual('pm.a', 'bank_transfer');
  -- an accepted quote of customer a, made into an order further down
  v_q := pg_temp.run_as(1, format(
    $s$select public.save_customer_quote_draft_v1(%L, null, null, %L, null, null, '', 'PO-77', '', %L::jsonb)::text$s$,
    pg_temp.u(101), current_setting('pm.a'), pg_temp.lines()))::jsonb ->> 'quote_id';
  perform pg_temp.run_as(1, format($s$select public.send_customer_quote_v1(%L, %L, 1, 1)::text$s$, pg_temp.u(101), v_q));
  perform pg_temp.run_as(1, format(
    $s$select public.record_customer_quote_decision_v1(%L, %L, 1, 'accepted', pg_temp.today(), 'email', 'mail')::text$s$,
    pg_temp.u(101), v_q));
  perform set_config('pm.quote', v_q, false);
end $setup$;

-- ── PM-2: the order takes the customer's usual method; a method named on the order wins ──
select set_config('o.a', pg_temp.order_of(pg_temp.save('pm.a', null, null, null))::text, false);
select is(pg_temp.method(current_setting('o.a')::uuid, 1), 'bank_transfer',
  'a new order sending no header takes its customer''s usual method');
select is(pg_temp.read(current_setting('o.a')::uuid) #>> '{revisions,0,header,payment_method}', 'bank_transfer',
  'its JSON says the method in the revision''s header');
select set_config('o.b', pg_temp.order_of(pg_temp.save('pm.a', null, null, '{"payment_method": "card"}'))::text, false);
select is(pg_temp.method(current_setting('o.b')::uuid, 1), 'card', 'a method named on a new order wins over the customer''s');
select set_config('o.c', pg_temp.order_of(pg_temp.save('pm.a', null, null, '{"payment_method": null}'))::text, false);
select is(pg_temp.method(current_setting('o.c')::uuid, 1), '(none)', 'a new order naming no method has none');
select set_config('o.d', pg_temp.order_of(pg_temp.save('pm.b', null, null, '{}'))::text, false);
select is(pg_temp.method(current_setting('o.d')::uuid, 1), '(none)', 'a customer without a usual method leaves it empty');
select set_config('o.q', pg_temp.run_as(1, format('select public.create_order_from_quote_v1(%L, %L)::text',
  pg_temp.u(101), current_setting('pm.quote')))::jsonb ->> 'order_id', false);
select is(pg_temp.method(current_setting('o.q')::uuid, 1) || '|' ||
          (select header ->> 'currency' from public.customer_order_revisions
            where order_id = current_setting('o.q')::uuid and revision = 1), 'bank_transfer|EUR',
  'an order made from a quote takes its customer''s usual method beside its currency');

-- a draft's later saves
select is(pg_temp.code(pg_temp.save('pm.a', current_setting('o.a')::uuid, 1, null)), 'ok', 'a save sending no header');
select is(pg_temp.method(current_setting('o.a')::uuid, 1), 'bank_transfer', 'keeps the method');
select is(pg_temp.code(pg_temp.save('pm.a', current_setting('o.a')::uuid, 2, '{"payment_method": null}')), 'ok',
  'a save sending the method as null');
select is(pg_temp.method(current_setting('o.a')::uuid, 1), '(none)',
  'takes it away, and a draft saved again takes no usual method back');
select is(pg_temp.code(pg_temp.save('pm.a', current_setting('o.a')::uuid, 3, '{"payment_method": "cash"}')) || '|' ||
          pg_temp.method(current_setting('o.a')::uuid, 1), 'ok|cash', 'a method sent on a draft is the draft''s');

-- ── PM-3: frozen at confirmation, unmoved by the customer's, carried by an amendment ──
select is(pg_temp.code(pg_temp.run_as(1, format('select public.confirm_customer_order_v1(%L, %L, 1, 1)::text',
  pg_temp.u(101), current_setting('o.b')))), 'ok', 'fixture: the order paid by card is confirmed');
select is((select frozen #>> '{header,payment_method}' from public.customer_order_revisions
            where order_id = current_setting('o.b')::uuid and revision = 1), 'card',
  'the confirmation freezes the method with the header');
select is(pg_temp.code(pg_temp.set_usual('pm.a', 'cash')), 'ok', 'fixture: the customer pays in cash as a rule now');
select is(pg_temp.read(current_setting('o.b')::uuid) #>> '{revisions,0,header,payment_method}', 'card',
  'the confirmed order still says card');
select is(pg_temp.code(pg_temp.run_as(1, format('select public.amend_customer_order_v1(%L, %L)::text',
  pg_temp.u(101), current_setting('o.b')))) || '|' || pg_temp.method(current_setting('o.b')::uuid, 2), 'ok|card',
  'an amendment carries the method of the revision it copies, not the customer''s new one');
select is(pg_temp.method(pg_temp.order_of(pg_temp.save('pm.a', null, null, null)), 1), 'cash',
  'a new order of that customer takes the new usual method');

-- ── PM-4: the invoice draft takes the method and the invoice copies it; the order keeps saying it ──
select is(pg_temp.code(pg_temp.run_as(1, format(
  $s$select public.prepare_order_invoice_v1(%L, %L, pg_temp.today(), pg_temp.today() + 30)::text$s$,
  pg_temp.u(101), current_setting('o.q')))), 'DKQ03', 'fixture: a draft order is not invoiced');
do $invoice$
declare v_prep jsonb;
begin
  perform pg_temp.run_as(1, format('select public.confirm_customer_order_v1(%L, %L, 1, 1)::text',
    pg_temp.u(101), current_setting('o.q')));
  v_prep := pg_temp.run_as(1, format(
    $s$select public.prepare_order_invoice_v1(%L, %L, pg_temp.today(), pg_temp.today() + 30)::text$s$,
    pg_temp.u(101), current_setting('o.q')))::jsonb;
  perform pg_temp.run_as(1, format($s$select public.invoice_customer_order_v1(%L, %L, %s, %L)::text$s$,
    pg_temp.u(101), current_setting('o.q'), v_prep ->> 'draft_revision', gen_random_uuid()));
end $invoice$;
select is(pg_temp.read(current_setting('o.q')::uuid) ->> 'status', 'invoiced', 'fixture: the order of the quote is invoiced');
select is((select coalesce(d.payment_method, '(none)') || '|' || coalesce(i.payment_method, '(none)')
             from public.standalone_invoice_drafts d join public.invoices i on i.id = d.issued_invoice_id
            where d.origin_order_id = current_setting('o.q')::uuid), 'bank_transfer|bank_transfer',
  'the draft and the invoice of the order say the method the order agreed on');
select is(pg_temp.read(current_setting('o.q')::uuid) #>> '{revisions,0,header,payment_method}', 'bank_transfer',
  'the invoiced order still says how it is paid');

select * from finish();
rollback;
