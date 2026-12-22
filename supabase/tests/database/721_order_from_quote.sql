-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4623 SO2 (1120): an accepted quote becomes an order, as the real roles. The issuer makes the order of an accepted
-- quote: a draft with the quote's customer, lines (their identities kept), reference and notes, naming its quote, and
-- the quote names it. A second issuer asking for the same quote, and the first asking again after a lost answer, get
-- the same order: one quote, one order. A quote with an order that stands is no longer invoiced directly; one whose
-- order was cancelled is, as before. A quote that is not accepted, or was invoiced, makes no order; a coworker, a
-- stranger, an assistant and an anonymous caller make none; with the orders switched off the command refuses and the
-- quote converts as before. Making an order writes no invoice, ledger entry or invoice number. Rolled back.
begin;
select plan(29);

create function pg_temp.u(n int) returns uuid language sql as $$
  select ('00000000-0000-4000-8000-00004624' || lpad(n::text, 4, '0'))::uuid;
$$;
create function pg_temp.today() returns date language sql stable security definer as $$
  select public.workspace_today(pg_temp.u(101))
$$;
-- the day of business ws: workspace_today is not the caller's to execute (0766), so the fixture reads it as its owner
create function pg_temp.today_of(ws int) returns date language sql stable security definer as $$
  select public.workspace_today(pg_temp.u(ws))
$$;
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'fromquote' || n || '@example.test', '', now(), now(), now() from generate_series(1, 4) n;
-- 1 owner and issuer, 2 a second issuer (admin), 3 coworker, 4 stranger (owner of another business, whose business
-- has the quotes but not the orders)
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address, role_permissions)
values (pg_temp.u(101), 'From quote 4623', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
        '{"invoicing": true, "standaloneInvoicing": true, "billingCustomers": true, "customerQuotes": true, "salesOrders": true}',
        'vat_registered', 'FR40303265045', '30326504500014', '4 avenue de Castelnau', 'Pézenas', '34120',
        '4 avenue de Castelnau, 34120 Pézenas',
        '{"admin": ["issueInvoices", "viewFinances"], "member": ["makeReservations"]}'),
       (pg_temp.u(102), 'Quotes only 4623', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(4),
        '{"invoicing": true, "standaloneInvoicing": true, "billingCustomers": true, "customerQuotes": true}',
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
values (pg_temp.u(301), pg_temp.u(101), 'Normal 20 %', 20, 'S', true, true, '2000-01-01'),
       (pg_temp.u(302), pg_temp.u(102), 'Normal 20 %', 20, 'S', true, true, '2000-01-01')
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
grant execute on all functions in schema pg_temp to authenticated, anon;

create function pg_temp.line(p_qty text, p_price text) returns jsonb language sql as $$
  select jsonb_build_object('description', 'Linen apron', 'quantity', p_qty,
    'unit_price', p_price, 'basis', 'net', 'supply', 'general', 'base_quantity', '1',
    'unit', jsonb_build_object('code', 'piece', 'label', 'pc', 'un_ece_code', 'C62'))
$$;
-- the money making an order must leave alone
create function pg_temp.books() returns text language sql as $$
  select (select count(*) from public.invoices where workspace_id = pg_temp.u(101))::text || '|' ||
         (select count(*) from public.ledger_entries where workspace_id = pg_temp.u(101))::text || '|' ||
         coalesce((select next_value::text from public.number_sequences
                    where workspace_id = pg_temp.u(101) and journal = 'invoice'), '-')
$$;
-- a quote of business n's owner, sent; accepted when asked. Returns its id.
create function pg_temp.quote(n int, ws int, p_accept boolean) returns text language plpgsql as $f$
declare v_customer text; v_q text;
begin
  v_customer := pg_temp.as_user(n, format(
    $s$select public.billing_customer_create_v1(%L, '{"company": "Atelier Lumi", "street": "1 rue du Port", "postal_code": "34120", "city": "Pezenas", "country_code": "FR", "vat_id": "FR12345678901"}'::jsonb, 'business')::text$s$,
    pg_temp.u(ws)));
  v_q := pg_temp.as_user(n, format(
    $s$select public.save_customer_quote_draft_v1(%L, null, null, %L, null, null, 'BUYER-1', 'PO-77', 'Deliver to the back door', %L::jsonb)::text$s$,
    pg_temp.u(ws), v_customer, jsonb_build_array(pg_temp.line('3', '40'), pg_temp.line('1', '15'))::text))::jsonb ->> 'quote_id';
  perform pg_temp.as_user(n, format($s$select public.send_customer_quote_v1(%L, %L, 1, 1)::text$s$, pg_temp.u(ws), v_q));
  if p_accept then
    perform pg_temp.as_user(n, format(
      $s$select public.record_customer_quote_decision_v1(%L, %L, 1, 'accepted', pg_temp.today_of(%s), 'email', 'mail')::text$s$,
      pg_temp.u(ws), v_q, ws));
  end if;
  return v_q;
end $f$;
create function pg_temp.make(n int, p_quote text, p_claims jsonb default '{}'::jsonb) returns text language sql as $$
  select pg_temp.as_user(n, format($s$select public.create_order_from_quote_v1(%L, %L)::text$s$,
    pg_temp.u(101), p_quote), p_claims)
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;

do $setup$ begin
  perform set_config('q.a', pg_temp.quote(1, 101, true), false);   -- accepted: becomes the order
  perform set_config('q.b', pg_temp.quote(1, 101, false), false);  -- sent, no answer
  perform set_config('q.c', pg_temp.quote(1, 101, true), false);   -- accepted: its order is cancelled
  perform set_config('q.d', pg_temp.quote(4, 102, true), false);   -- accepted, in the business without orders
  perform set_config('t.books', pg_temp.books(), false);
end $setup$;
select ok(current_setting('q.a') ~ '^[0-9a-f-]{36}$', 'a quote of the business');
select is((select string_agg(status, ',' order by id::text) from public.customer_quotes
            where id in (current_setting('q.a')::uuid, current_setting('q.c')::uuid, current_setting('q.d')::uuid)),
          'accepted,accepted,accepted', 'the three answered quotes of the fixture are accepted');

-- ── who makes none ──
select is(pg_temp.make(1, current_setting('q.b')), 'ERR DKQ03', 'a quote with no answer makes no order');
select is(pg_temp.make(1, gen_random_uuid()::text), 'ERR DKQ01', 'an unknown quote makes no order');
select is(pg_temp.make(1, current_setting('q.d')), 'ERR DKQ01', 'another business''s quote is unknown here');
select ok(pg_temp.make(3, current_setting('q.a')) like 'ERR %', 'a coworker makes no order');
select ok(pg_temp.make(4, current_setting('q.a')) like 'ERR %', 'a stranger makes no order');
select is(pg_temp.make(1, current_setting('q.a'), '{"client_id": "assistant"}'::jsonb), 'ERR DKQ07',
  'an assistant makes no order');
select is(has_function_privilege('anon', 'public.create_order_from_quote_v1(uuid,uuid)', 'execute'), false,
  'an anonymous caller cannot ask');
select is((select count(*)::int from public.customer_orders where workspace_id = pg_temp.u(101)), 0,
  'nothing was made by a refusal');

-- ── the issuer makes it ──
select set_config('o.a', pg_temp.make(1, current_setting('q.a')), false);
-- the answer itself, so a refusal shows its code before it is read as json
select unalike(current_setting('o.a'), 'ERR%', 'the issuer''s request is answered, not refused');
select is(current_setting('o.a')::jsonb ->> 'replayed', 'false', 'the issuer makes the order of the accepted quote');
select is((select status || '|' || (origin_quote_id = current_setting('q.a')::uuid)::text from public.customer_orders
            where id = (current_setting('o.a')::jsonb ->> 'order_id')::uuid), 'draft|true',
  'the order is a draft that names its quote');
select is((select o.subject_member_id from public.customer_orders o
            where o.id = (current_setting('o.a')::jsonb ->> 'order_id')::uuid),
          (select q.subject_member_id from public.customer_quotes q where q.id = current_setting('q.a')::uuid),
  'the order is for the quote''s customer');
select is((select jsonb_agg(l ->> 'line_id' order by l ->> 'line_id') from public.customer_order_revisions r,
                  jsonb_array_elements(r.lines) l
            where r.order_id = (current_setting('o.a')::jsonb ->> 'order_id')::uuid),
          (select jsonb_agg(l ->> 'line_id' order by l ->> 'line_id') from public.customer_quote_revisions r,
                  jsonb_array_elements(r.lines) l
            where r.quote_id = current_setting('q.a')::uuid and r.revision = 1),
  'the order carries the accepted revision''s lines with their identities');
select is((select buyer_reference || '|' || notes from public.customer_order_revisions
            where order_id = (current_setting('o.a')::jsonb ->> 'order_id')::uuid),
  'PO-77|Deliver to the back door', 'the customer''s purchase order is the order''s reference, the notes follow');

-- ── one quote, one order ──
select is(pg_temp.make(2, current_setting('q.a'))::jsonb ->> 'order_id', current_setting('o.a')::jsonb ->> 'order_id',
  'a second issuer asking for the same quote gets the same order');
select is(pg_temp.make(1, current_setting('q.a'))::jsonb ->> 'replayed', 'true',
  'asking again after a lost answer answers the order that exists');
select is((select count(*)::int from public.customer_orders where origin_quote_id = current_setting('q.a')::uuid), 1,
  'the quote has one order');

-- ── each names the other ──
select is(pg_temp.as_user(1, format($s$select public.customer_quote_v1(%L, %L) #>> '{order,order_id}'$s$,
  pg_temp.u(101), current_setting('q.a'))), current_setting('o.a')::jsonb ->> 'order_id', 'the quote names its order');
select is(pg_temp.as_user(1, format($s$select public.customer_order_v1(%L, %L) ->> 'origin_quote_reference'$s$,
  pg_temp.u(101), current_setting('o.a')::jsonb ->> 'order_id')),
  (select reference from public.customer_quotes where id = current_setting('q.a')::uuid), 'the order names its quote');

-- ── the quote is invoiced from its order, not beside it ──
select is(pg_temp.as_user(1, format($s$select public.prepare_quote_conversion_v1(%L, %L, pg_temp.today(), pg_temp.today() + 7)::text$s$,
  pg_temp.u(101), current_setting('q.a'))), 'ERR DKQ03', 'a quote with an order is not prepared for an invoice');
select is(pg_temp.as_user(1, format($s$select public.convert_customer_quote_v1(%L, %L, 1, gen_random_uuid())::text$s$,
  pg_temp.u(101), current_setting('q.a'))), 'ERR DKQ03', 'a quote with an order is not converted');
select is((select status from public.customer_quotes where id = current_setting('q.a')::uuid), 'accepted',
  'the quote stays accepted until its order is invoiced');
select is(pg_temp.books(), current_setting('t.books'), 'making the order wrote no invoice, ledger entry or number');

-- ── an order that was cancelled leaves its quote to be invoiced as before ──
do $cancel$
declare v_o jsonb;
begin
  v_o := pg_temp.make(1, current_setting('q.c'))::jsonb;
  perform pg_temp.as_user(1, format($s$select public.confirm_customer_order_v1(%L, %L, 1, 1)::text$s$,
    pg_temp.u(101), v_o ->> 'order_id'));
  perform set_config('o.c', pg_temp.as_user(1, format($s$select public.cancel_customer_order_v1(%L, %L, 'The customer withdrew')::text$s$,
    pg_temp.u(101), v_o ->> 'order_id')), false);
end $cancel$;
select is(current_setting('o.c')::jsonb ->> 'status', 'cancelled', 'the second quote''s order is confirmed, then cancelled');
select ok(pg_temp.as_user(1, format($s$select public.prepare_quote_conversion_v1(%L, %L, pg_temp.today(), pg_temp.today() + 7)::text$s$,
  pg_temp.u(101), current_setting('q.c'))) not like 'ERR %', 'its quote is prepared for an invoice as before');

-- ── the orders switched off: the quote converts as before ──
select is(pg_temp.as_user(4, format($s$select public.create_order_from_quote_v1(%L, %L)::text$s$,
  pg_temp.u(102), current_setting('q.d'))), 'ERR DKQ10', 'with the orders off no order is made');
select ok(pg_temp.as_user(4, format($s$select public.prepare_quote_conversion_v1(%L, %L, pg_temp.today_of(102), pg_temp.today_of(102) + 7)::text$s$,
  pg_temp.u(102), current_setting('q.d'))) not like 'ERR %',
  'and the accepted quote is prepared for its invoice as today');

select * from finish();
rollback;
