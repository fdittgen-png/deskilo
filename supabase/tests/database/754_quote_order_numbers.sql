-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4996 scope 1 (1160): a quotation and a sales order take their number from their own series when they are created.
-- A drafted quote is QUO- numbered and a drafted order ORD- numbered at once, each the number its series previewed;
-- two creations one after the other take two consecutive numbers and a refused creation takes none (the draw is
-- next_document_number's, inside the creating transaction, with the series row locked); any insert is numbered, one
-- that brings its number keeps it; sending and confirming keep the number; the drafts that had none are numbered in
-- creation order (the backfill of 1160, its loop copied here); only a member with manageBilling changes the series,
-- and a changed series numbers the next document. Rolled back.
begin;
select plan(19);

create function pg_temp.u(n int) returns uuid language sql as $$
  select ('00000000-0000-4000-8000-00004996' || lpad(n::text, 4, '0'))::uuid;
$$;
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'numbers' || n || '@example.test', '', now(), now(), now() from generate_series(1, 3) n;
-- 1 owner and issuer, 2 finance reader (admin holding only viewFinances), 3 coworker
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address, role_permissions)
values (pg_temp.u(101), 'Numbers 4996', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
        '{"invoicing": true, "standaloneInvoicing": true, "billingCustomers": true, "customerQuotes": true, "salesOrders": true, "numberSequences": true}',
        'vat_registered', 'FR40303265045', '30326504500014', '4 avenue de Castelnau', 'Pézenas', '34120',
        '4 avenue de Castelnau, 34120 Pézenas', '{"admin": ["viewFinances"], "member": ["makeReservations"]}');
-- its first invoice waits for no answer about VAT
update public.workspaces set vat_regime_confirmed_at = now()
 where id = pg_temp.u(101);
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
values (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
       (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, true, 'active', '2026-01-01'),
       (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, false, 'active', '2026-01-01');
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, active, valid_from)
values (pg_temp.u(301), pg_temp.u(101), 'Normal 20 %', 20, 'S', true, true, '2000-01-01')
on conflict do nothing;

create function pg_temp.as_user(n int, p_sql text) returns text language plpgsql as $f$
declare v text;
begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(n), 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  execute p_sql into v;
  execute 'reset role';
  return coalesce(nullif(v, ''), 'ok');
exception when others then
  execute 'reset role';
  return 'ERR ' || sqlstate;
end $f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

create function pg_temp.line() returns jsonb language sql as $$
  select jsonb_build_array(jsonb_build_object('description', 'Linen apron', 'quantity', '2',
    'unit_price', '24', 'basis', 'net', 'supply', 'general', 'base_quantity', '1',
    'unit', jsonb_build_object('code', 'piece', 'label', 'pc', 'un_ece_code', 'C62')))
$$;
create function pg_temp.quote(p_until text default null) returns text language sql as $$
  select pg_temp.as_user(1, format(
    $s$select public.save_customer_quote_draft_v1(%L, null, null, %L, null, %L, '', '', '', %L::jsonb) ->> 'quote_id'$s$,
    pg_temp.u(101), current_setting('t.customer'), p_until, pg_temp.line()::text))
$$;
create function pg_temp.order_() returns text language sql as $$
  select pg_temp.as_user(1, format(
    $s$select public.save_customer_order_draft_v1(%L, null, null, %L, null, null, '', '', %L::jsonb) ->> 'order_id'$s$,
    pg_temp.u(101), current_setting('t.customer'), pg_temp.line()::text))
$$;
create function pg_temp.preview(p_journal text) returns text language sql as $$
  select pg_temp.as_user(1, format($s$select public.preview_document_number(%L, %L)$s$, pg_temp.u(101), p_journal))
$$;
create function pg_temp.qref(p_id text) returns text language sql as $$
  select reference from public.customer_quotes where id = p_id::uuid
$$;
create function pg_temp.oref(p_id text) returns text language sql as $$
  select reference from public.customer_orders where id = p_id::uuid
$$;
create function pg_temp.counter(p_ref text) returns int language sql as $$
  select substring(p_ref from '(\d+)$')::int
$$;
create function pg_temp.next(p_journal text) returns bigint language sql as $$
  select next_value from public.number_sequences where workspace_id = pg_temp.u(101) and journal = p_journal
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;

select set_config('t.customer', pg_temp.as_user(1, format(
  $s$select public.billing_customer_create_v1(%L, '{"company": "Atelier Lumi", "street": "1 rue du Port", "postal_code": "34120", "city": "Pezenas", "country_code": "FR", "vat_id": "FR12345678901"}'::jsonb, 'business')::text$s$,
  pg_temp.u(101))), false);

-- ── a quotation is numbered when it is created ──
select set_config('p.q', pg_temp.preview('quote'), false);
select set_config('q.a', pg_temp.quote(), false);
select is(pg_temp.qref(current_setting('q.a')), current_setting('p.q'),
  'a new quote takes the number its series previewed: ' || coalesce(pg_temp.qref(current_setting('q.a')), '-'));
select ok(pg_temp.qref(current_setting('q.a')) like 'QUO-%', 'from the quote series, while it is still a draft');
select set_config('q.b', pg_temp.quote(), false);
select is(pg_temp.counter(pg_temp.qref(current_setting('q.b'))), pg_temp.counter(pg_temp.qref(current_setting('q.a'))) + 1,
  'the next creation takes the next number');
select isnt(pg_temp.qref(current_setting('q.b')), pg_temp.qref(current_setting('q.a')), 'two creations never share one');
select is(pg_temp.quote('2000-01-01'), 'ERR DKQ06', 'a refused creation');
select set_config('q.c', pg_temp.quote(), false);
select is(pg_temp.counter(pg_temp.qref(current_setting('q.c'))), pg_temp.counter(pg_temp.qref(current_setting('q.b'))) + 1,
  'took no number: the series has no gap');

-- ── a sales order is numbered when it is created ──
select set_config('p.o', pg_temp.preview('order'), false);
select set_config('o.a', pg_temp.order_(), false);
select is(pg_temp.oref(current_setting('o.a')), current_setting('p.o'),
  'a new order takes the number its series previewed: ' || coalesce(pg_temp.oref(current_setting('o.a')), '-'));
select ok(pg_temp.oref(current_setting('o.a')) like 'ORD-%', 'from the order series, while it is still a draft');
select set_config('o.b', pg_temp.order_(), false);
select is(pg_temp.counter(pg_temp.oref(current_setting('o.b'))), pg_temp.counter(pg_temp.oref(current_setting('o.a'))) + 1,
  'the next order takes the next number');
select is(pg_temp.next('order'), 3::bigint, 'two orders drew 1 and 2: the series stands at 3');
-- any command that inserts an order (an order made from a quote, a later one) is numbered by the same draw
insert into public.customer_orders (id, workspace_id, subject_member_id)
values (pg_temp.u(401), pg_temp.u(101), current_setting('t.customer')::uuid);
select is(pg_temp.counter(pg_temp.oref(pg_temp.u(401)::text)), 3, 'whichever command inserts an order, it is numbered');
insert into public.customer_quotes (id, workspace_id, subject_member_id, reference)
values (pg_temp.u(402), pg_temp.u(101), current_setting('t.customer')::uuid, 'QUO-KEPT');
select is(pg_temp.qref(pg_temp.u(402)::text), 'QUO-KEPT', 'a row inserted with its number keeps it');

-- ── sending and confirming keep the number ──
select is(pg_temp.as_user(1, format($s$select public.send_customer_quote_v1(%L, %L, 1, 1) ->> 'reference'$s$,
  pg_temp.u(101), current_setting('q.a'))), pg_temp.qref(current_setting('q.a')), 'a sent quote keeps the number it was created with');
select is(pg_temp.as_user(1, format($s$select public.confirm_customer_order_v1(%L, %L, 1, 1) ->> 'reference'$s$,
  pg_temp.u(101), current_setting('o.a'))), pg_temp.oref(current_setting('o.a')), 'a confirmed order keeps the number it was created with');

-- ── the drafts that had no number are numbered in creation order ──
alter table public.customer_quotes disable trigger customer_quotes_number;
insert into public.customer_quotes (id, workspace_id, subject_member_id)
values (pg_temp.u(411), pg_temp.u(101), current_setting('t.customer')::uuid),
       (pg_temp.u(412), pg_temp.u(101), current_setting('t.customer')::uuid),
       (pg_temp.u(413), pg_temp.u(101), current_setting('t.customer')::uuid);
alter table public.customer_quotes disable trigger zz_system_columns_stamp;
-- created in the opposite order of their ids: 413 first, 411 last
update public.customer_quotes set created_datetime = now() - make_interval(days => (id = pg_temp.u(413))::int * 3
                                                                           + (id = pg_temp.u(412))::int * 2
                                                                           + (id = pg_temp.u(411))::int)
 where id in (pg_temp.u(411), pg_temp.u(412), pg_temp.u(413));
alter table public.customer_quotes enable trigger zz_system_columns_stamp;
alter table public.customer_quotes enable trigger customer_quotes_number;
select set_config('b.from', (pg_temp.next('quote'))::text, false);
-- 1160's backfill loop
do $backfill$
declare r record;
begin
  for r in select q.id, q.workspace_id from public.customer_quotes q
            where q.reference is null order by q.workspace_id, q.created_datetime, q.id loop
    update public.customer_quotes set reference = public.next_document_number(r.workspace_id, 'quote')
     where id = r.id;
  end loop;
end
$backfill$;
select is((select string_agg(pg_temp.counter(reference)::text, ',' order by created_datetime)
             from public.customer_quotes where id in (pg_temp.u(411), pg_temp.u(412), pg_temp.u(413))),
  format('%s,%s,%s', current_setting('b.from'), current_setting('b.from')::int + 1, current_setting('b.from')::int + 2),
  'the unnumbered drafts are numbered in the order they were created, from where the series stands');

-- ── only a member with the right changes the series ──
select is(pg_temp.as_user(2, format($s$select public.set_number_sequence(%L, 'quote', 'OFFER-', '', 'year', 4, 'yearly')::text$s$,
  pg_temp.u(101))), 'ERR DKN01', 'a finance reader does not change the quote series');
select is(pg_temp.as_user(3, format($s$select public.set_number_sequence(%L, 'order', 'X-', '', 'none', 4, 'never')::text$s$,
  pg_temp.u(101))), 'ERR DKN01', 'nor does a coworker change the order series');
select is(pg_temp.as_user(1, format($s$select public.set_number_sequence(%L, 'quote', 'OFFER-', '', 'none', 5, 'never')::text$s$,
  pg_temp.u(101))), 'ok', 'the owner sets the quote series');
select set_config('q.d', pg_temp.quote(), false);
select is(pg_temp.qref(current_setting('q.d')), 'OFFER-' || lpad((current_setting('b.from')::int + 3)::text, 5, '0'),
  'and the next quote is numbered by it, the counter carried on');

select * from finish();
rollback;
