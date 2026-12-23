-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The invoice of an order says how it will be paid: prepare_order_invoice_v1 takes the method of the revision in
-- force onto the draft, again each time it prepares it, and the issuer copies it to the invoice. An invoice without an
-- order, as every one issued before, has none. The method stands outside the signature: the check passes whatever it says,
-- and nothing signed names it. An issued invoice keeps it: no update changes it. Rolled back.
begin;
select plan(17);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00536920' || lpad(n::text, 4, '0'))::uuid;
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
create function pg_temp.today() returns date language sql stable security definer as $$
  select public.workspace_today(pg_temp.u(101))
$$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'invoicemethod' || n || '@example.test', '', now(), now(), now() from generate_series(1, 1) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address)
values (pg_temp.u(101), 'Invoice method', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
        '{"invoicing": true, "standaloneInvoicing": true, "billingCustomers": true, "customerQuotes": true, "salesOrders": true}',
        'vat_registered', 'FR40303265045', '30326504500014', '4 avenue de Castelnau', 'Pézenas', '34120',
        '4 avenue de Castelnau, 34120 Pézenas');
-- its first invoice waits for no answer about VAT
update public.workspaces set vat_regime_confirmed_at = now() where id = pg_temp.u(101);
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

-- p_sql run as the issuer; an answer that refuses stops the file with its code instead of a wrong assertion further on
create function pg_temp.must(p_what text, p_sql text) returns jsonb language plpgsql as $f$
declare v text := pg_temp.run_as(1, p_sql);
begin
  if v is null or v = 'null' or v like 'ERR %' then raise exception 'fixture: % answered %', p_what, v; end if;
  return v::jsonb;
end $f$;
-- a confirmed order whose first save names the header p_h
create function pg_temp.confirmed(p_h jsonb) returns uuid language plpgsql as $f$
declare v jsonb;
begin
  v := pg_temp.must('the save of an order', format(
    $s$select public.save_customer_order_draft_v1(%L, null, null, %L, null, null, 'PO-12', 'Aprons', %L::jsonb, %L::jsonb)::text$s$,
    pg_temp.u(101), current_setting('pm.a'), pg_temp.lines(), p_h));
  perform pg_temp.must('the confirmation', format('select public.confirm_customer_order_v1(%L, %L, %s, %s)::text',
    pg_temp.u(101), v ->> 'order_id', v ->> 'revision', v ->> 'version'));
  return (v ->> 'order_id')::uuid;
end $f$;
create function pg_temp.prepared(p_o uuid) returns jsonb language sql as $$
  select pg_temp.must('the invoice draft', format(
    'select public.prepare_order_invoice_v1(%L, %L, pg_temp.today(), pg_temp.today() + 30)::text', pg_temp.u(101), p_o))
$$;
create function pg_temp.invoiced(p_o uuid) returns uuid language sql as $$
  select (pg_temp.must('the invoice', format('select public.invoice_customer_order_v1(%L, %L, %s, gen_random_uuid())::text',
    pg_temp.u(101), p_o, pg_temp.prepared(p_o) ->> 'draft_revision')) ->> 'invoice_id')::uuid
$$;
-- the method the draft of order p_o says; '(none)' when it says none, null when there is no draft
create function pg_temp.draft_method(p_o uuid) returns text language sql as $$
  select coalesce(payment_method, '(none)') from public.standalone_invoice_drafts where origin_order_id = p_o
$$;
create function pg_temp.invoice_method(p_i uuid) returns text language sql as $$
  select coalesce(payment_method, '(none)') from public.invoices where id = p_i
$$;
create function pg_temp.signature(p_i uuid) returns text language sql as $$
  select pg_temp.run_as(1, format('select public.verify_invoice_signature(%L)', p_i))
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;

do $setup$
declare v jsonb; v_o uuid;
begin
  v := pg_temp.must('a customer', format(
    $s$select to_jsonb(public.billing_customer_create_v1(%L, '{"company": "Atelier Lumi", "street": "1 rue du Port", "postal_code": "34120", "city": "Pezenas", "country_code": "FR", "vat_id": "FR12345678901"}'::jsonb, 'business'))::text$s$,
    pg_temp.u(101)));
  perform set_config('pm.a', v #>> '{}', false);
  -- the order paid by card, prepared and then invoiced
  v_o := pg_temp.confirmed('{"payment_method": "card"}');
  perform set_config('o.card', v_o::text, false);
  perform pg_temp.prepared(v_o);
  -- an order that names no method
  v_o := pg_temp.confirmed('{"payment_method": null}');
  perform set_config('o.none', v_o::text, false);
  perform set_config('i.none', pg_temp.invoiced(v_o)::text, false);
  -- an invoice without an order
  v := pg_temp.must('a draft without an order', format(
    $s$select public.save_standalone_invoice_draft_v1(%L, null, null, %L, pg_temp.today(), pg_temp.today() + 30, '', '', %L::jsonb)::text$s$,
    pg_temp.u(101), current_setting('pm.a'), pg_temp.lines()));
  v := pg_temp.must('an invoice without an order', format(
    'select public.issue_standalone_invoice_v1(%L, %L, %s, gen_random_uuid())::text',
    pg_temp.u(101), v ->> 'draft_id', v ->> 'revision'));
  perform set_config('i.alone', v ->> 'invoice_id', false);
end $setup$;

-- ── IM-1: from the order to the draft to the invoice ──
select is(pg_temp.draft_method(current_setting('o.card')::uuid), 'card', 'the draft says the method its order agreed on');
select set_config('i.card', pg_temp.invoiced(current_setting('o.card')::uuid)::text, false);
select is(pg_temp.invoice_method(current_setting('i.card')::uuid), 'card', 'the invoice says the method of its draft');
select is(pg_temp.draft_method(current_setting('o.none')::uuid) || '|' || pg_temp.invoice_method(current_setting('i.none')::uuid),
  '(none)|(none)', 'an order that names no method leaves its draft and its invoice without one');
select is(pg_temp.invoice_method(current_setting('i.alone')::uuid), '(none)', 'an invoice without an order has none');

-- ── IM-2: an amendment that agreed on another method is followed ──
do $amended$
declare v_o uuid := pg_temp.confirmed('{"payment_method": "bank_transfer"}'); v jsonb;
begin
  perform set_config('o.amended', v_o::text, false);
  perform pg_temp.prepared(v_o);
  perform set_config('d.before', pg_temp.draft_method(v_o), false);
  v := pg_temp.must('the amendment', format('select public.amend_customer_order_v1(%L, %L)::text', pg_temp.u(101), v_o));
  v := pg_temp.must('its save', format(
    $s$select public.save_customer_order_draft_v1(%L, %L, %s, %L, null, null, 'PO-12', 'Aprons', %L::jsonb, '{"payment_method": "paypal"}'::jsonb)::text$s$,
    pg_temp.u(101), v_o, v ->> 'version', current_setting('pm.a'), pg_temp.lines()));
  perform pg_temp.must('its confirmation', format('select public.confirm_customer_order_v1(%L, %L, %s, %s)::text',
    pg_temp.u(101), v_o, v ->> 'revision', v ->> 'version'));
  perform set_config('i.amended', pg_temp.invoiced(v_o)::text, false);
end $amended$;
select is(current_setting('d.before'), 'bank_transfer', 'the first draft says the first method');
select is(pg_temp.draft_method(current_setting('o.amended')::uuid) || '|' || pg_temp.invoice_method(current_setting('i.amended')::uuid),
  'paypal|paypal', 'prepared again after the amendment, the draft and the invoice say the method in force');

-- ── IM-3: outside the signature ──
select is(pg_temp.signature(current_setting('i.card')::uuid), 'verified', 'the invoice with a method passes the signature check');
select is(pg_temp.signature(current_setting('i.none')::uuid), 'verified', 'the one without passes it too');
select is(pg_temp.signature(current_setting('i.alone')::uuid), 'verified', 'and so does the invoice without an order');
select is((select count(*)::int from public.invoices i where i.workspace_id = pg_temp.u(101)
            and (to_jsonb(i) - 'payment_method')::text like '%"payment\_method"%'), 0,
  'no signed or frozen part of an invoice names the method');
-- the guard is lifted for these rows only, to ask the check about another method on the same signed content
set local session_replication_role = replica;
update public.invoices set payment_method = 'cash' where id = current_setting('i.card')::uuid;
set local session_replication_role = origin;
select is(pg_temp.invoice_method(current_setting('i.card')::uuid) || '|' || pg_temp.signature(current_setting('i.card')::uuid),
  'cash|verified', 'another method on the same content leaves the signature as it is');
set local session_replication_role = replica;
update public.invoices set payment_method = null where id = current_setting('i.card')::uuid;
set local session_replication_role = origin;
select is(pg_temp.invoice_method(current_setting('i.card')::uuid) || '|' || pg_temp.signature(current_setting('i.card')::uuid),
  '(none)|verified', 'and so does none, as on an invoice issued before');

-- ── IM-4: an issued invoice keeps its method, and a method is a word of the list ──
select throws_ok(format('update public.invoices set payment_method = ''card'' where id = %L', current_setting('i.card')),
  'DKI04', null, 'a method is never written on an issued invoice');
select throws_ok(format('update public.invoices set payment_method = null where id = %L', current_setting('i.amended')),
  'DKI04', null, 'nor taken from it');
select throws_ok(format('insert into public.standalone_invoice_drafts (workspace_id, subject_member_id, service_date, due_on, lines, payment_method) values (%L, %L, pg_temp.today(), pg_temp.today(), ''[]''::jsonb, ''barter'')',
  pg_temp.u(101), current_setting('pm.a')), '23514', null, 'a draft takes no word outside the list');
select is((select count(*)::int from pg_constraint where conname = 'invoices_payment_method_check'
            and conrelid = 'public.invoices'::regclass and pg_get_constraintdef(oid) like '%payment_method_ids()%'), 1,
  'an invoice holds a word of the same list');
select is((select string_agg(table_name || ':' || is_nullable || ':' || coalesce(column_default, 'none'), ',' order by table_name)
             from information_schema.columns where table_schema = 'public' and column_name = 'payment_method'
              and table_name in ('invoices', 'standalone_invoice_drafts')),
  'invoices:YES:none,standalone_invoice_drafts:YES:none', 'an invoice issued before reads none: the column has no default');

select * from finish();
rollback;
