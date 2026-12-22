-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4623 SO3 (1122): a confirmed order is invoiced whole and once, as the real roles. The issuer prepares the invoice of
-- a confirmed order (the real issuer's preview, set against what the order froze) and issues it; a second issuer with
-- another request identity, and the first asking again after a lost answer, get the same invoice: one invoice, one
-- number, the books moved once. The order becomes invoiced; the quote behind an order becomes converted and names the
-- same invoice. A draft, a cancelled order, an order with an open amendment and an invoiced order are refused; the
-- order's invoice draft changes only through the order. An order names its payment terms while it is a draft and its
-- invoice takes them. A coworker, a stranger, an assistant and an anonymous caller invoice nothing. A business with
-- confirmed orders can be deleted and they go with it. Rolled back.
begin;
select plan(40);

create function pg_temp.u(n int) returns uuid language sql as $$
  select ('00000000-0000-4000-8000-00004625' || lpad(n::text, 4, '0'))::uuid;
$$;
create function pg_temp.today() returns date language sql stable security definer as $$
  select public.workspace_today(pg_temp.u(101))
$$;
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'invoiced' || n || '@example.test', '', now(), now(), now() from generate_series(1, 4) n;
-- 1 owner and issuer, 2 a second issuer (admin), 3 coworker, 4 stranger (owner of another business with orders)
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address, role_permissions)
values (pg_temp.u(101), 'Invoiced 4623', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
        '{"invoicing": true, "standaloneInvoicing": true, "billingCustomers": true, "customerQuotes": true, "salesOrders": true, "paymentTermProfiles": true}',
        'vat_registered', 'FR40303265045', '30326504500014', '4 avenue de Castelnau', 'Pézenas', '34120',
        '4 avenue de Castelnau, 34120 Pézenas',
        '{"admin": ["issueInvoices", "viewFinances"], "member": ["makeReservations"]}'),
       (pg_temp.u(102), 'Other 4623', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(4),
        '{"invoicing": true, "standaloneInvoicing": true, "billingCustomers": true, "salesOrders": true}',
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
insert into public.payment_term_profiles (id, workspace_id, code, label, due_days, end_of_month, is_default) values
  (pg_temp.u(401), pg_temp.u(101), 'p_default', 'Thirty', 30, false, true),
  (pg_temp.u(402), pg_temp.u(101), 'p_quick', 'Quick', 7, false, false);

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
create function pg_temp.books() returns text language sql as $$
  select (select count(*) from public.invoices where workspace_id = pg_temp.u(101))::text || '|' ||
         (select count(*) from public.ledger_entries where workspace_id = pg_temp.u(101))::text || '|' ||
         coalesce((select next_value::text from public.number_sequences
                    where workspace_id = pg_temp.u(101) and journal = 'invoice'), '-')
$$;
-- an order of business ws for user n's customer, drafted; confirmed when asked. Returns its id.
create function pg_temp.order_of(n int, ws int, p_customer text, p_confirm boolean) returns text language plpgsql as $f$
declare v_o text;
begin
  v_o := pg_temp.as_user(n, format(
    $s$select public.save_customer_order_draft_v1(%L, null, null, %L, null, null, 'PO-12', 'By telephone', %L::jsonb)::text$s$,
    pg_temp.u(ws), p_customer, jsonb_build_array(pg_temp.line('12', '24'))::text))::jsonb ->> 'order_id';
  if p_confirm then
    perform pg_temp.as_user(n, format($s$select public.confirm_customer_order_v1(%L, %L, 1, 1)::text$s$, pg_temp.u(ws), v_o));
  end if;
  return v_o;
end $f$;
create function pg_temp.prepare(n int, p_order text, p_claims jsonb default '{}'::jsonb) returns text language sql as $$
  select pg_temp.as_user(n, format($s$select public.prepare_order_invoice_v1(%L, %L, pg_temp.today(), pg_temp.today() + 30)::text$s$,
    pg_temp.u(101), p_order), p_claims)
$$;
create function pg_temp.invoice(n int, p_order text, p_rev int, p_request text) returns text language sql as $$
  select pg_temp.as_user(n, format($s$select public.invoice_customer_order_v1(%L, %L, %s, %L)::text$s$,
    pg_temp.u(101), p_order, p_rev, p_request))
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;

do $setup$
declare v_q text; v_customer text;
begin
  v_customer := pg_temp.as_user(1, format(
    $s$select public.billing_customer_create_v1(%L, '{"company": "Atelier Lumi", "street": "1 rue du Port", "postal_code": "34120", "city": "Pezenas", "country_code": "FR", "vat_id": "FR12345678901"}'::jsonb, 'business')::text$s$,
    pg_temp.u(101)));
  perform set_config('t.customer', v_customer, false);
  perform set_config('o.a', pg_temp.order_of(1, 101, v_customer, true), false);   -- confirmed: invoiced
  perform set_config('o.b', pg_temp.order_of(1, 101, v_customer, false), false);  -- a draft
  perform set_config('o.d', pg_temp.order_of(1, 101, v_customer, true), false);   -- confirmed, then an amendment opens
  perform pg_temp.as_user(1, format($s$select public.amend_customer_order_v1(%L, %L)::text$s$, pg_temp.u(101), current_setting('o.d')));
  perform set_config('o.e', pg_temp.order_of(1, 101, v_customer, true), false);   -- confirmed, then cancelled
  perform pg_temp.as_user(1, format($s$select public.cancel_customer_order_v1(%L, %L, 'withdrawn')::text$s$, pg_temp.u(101), current_setting('o.e')));
  perform set_config('o.g', pg_temp.order_of(1, 101, v_customer, true), false);   -- confirmed, never prepared
  -- an accepted quote that becomes an order
  v_q := pg_temp.as_user(1, format(
    $s$select public.save_customer_quote_draft_v1(%L, null, null, %L, null, null, '', 'PO-77', '', %L::jsonb)::text$s$,
    pg_temp.u(101), v_customer, jsonb_build_array(pg_temp.line('3', '40'))::text))::jsonb ->> 'quote_id';
  perform pg_temp.as_user(1, format($s$select public.send_customer_quote_v1(%L, %L, 1, 1)::text$s$, pg_temp.u(101), v_q));
  perform pg_temp.as_user(1, format(
    $s$select public.record_customer_quote_decision_v1(%L, %L, 1, 'accepted', pg_temp.today(), 'email', 'mail')::text$s$,
    pg_temp.u(101), v_q));
  perform set_config('q.c', v_q, false);
  perform set_config('o.c', pg_temp.as_user(1, format($s$select public.create_order_from_quote_v1(%L, %L)::text$s$,
    pg_temp.u(101), v_q))::jsonb ->> 'order_id', false);
  perform pg_temp.as_user(1, format($s$select public.confirm_customer_order_v1(%L, %L, 1, 1)::text$s$,
    pg_temp.u(101), current_setting('o.c')));
  -- a draft order whose terms are named
  perform set_config('o.f', pg_temp.order_of(1, 101, v_customer, false), false);
end $setup$;
select ok(current_setting('o.a') ~ '^[0-9a-f-]{36}$', 'a confirmed order of the business');

-- ── who invoices nothing ──
select ok(pg_temp.prepare(3, current_setting('o.a')) like 'ERR %', 'a coworker prepares no invoice');
select ok(pg_temp.prepare(4, current_setting('o.a')) like 'ERR %', 'a stranger prepares no invoice');
select is(pg_temp.prepare(1, current_setting('o.a'), '{"client_id": "assistant"}'::jsonb), 'ERR DKQ07',
  'an assistant prepares no invoice');
select is(has_function_privilege('anon', 'public.prepare_order_invoice_v1(uuid,uuid,date,date)', 'execute'), false,
  'an anonymous caller cannot prepare');
select is(has_function_privilege('anon', 'public.invoice_customer_order_v1(uuid,uuid,integer,uuid,text)', 'execute'), false,
  'nor invoice');

-- ── what is not invoiced ──
select is(pg_temp.prepare(1, current_setting('o.b')), 'ERR DKQ03', 'a draft order is not invoiced');
select is(pg_temp.prepare(1, current_setting('o.d')), 'ERR DKQ03', 'an order with an open amendment is not invoiced');
select is(pg_temp.prepare(1, current_setting('o.e')), 'ERR DKQ03', 'a cancelled order is not invoiced');
select is(pg_temp.prepare(1, gen_random_uuid()::text), 'ERR DKQ01', 'an unknown order is not invoiced');
select is(pg_temp.invoice(1, current_setting('o.g'), 1, gen_random_uuid()::text), 'ERR DKQ03',
  'an order is not invoiced before its invoice is prepared');

-- ── prepared ──
select set_config('t.books', pg_temp.books(), false);
select set_config('p.a', pg_temp.prepare(1, current_setting('o.a')), false);
select ok(current_setting('p.a') not like 'ERR %', 'the issuer prepares the invoice of a confirmed order');
select is(current_setting('p.a')::jsonb ->> 'accepted_total_cents', '34560',
  'the preview is set against the total the order froze (12 aprons at 24.00 net, 20 % VAT)');
select is(current_setting('p.a')::jsonb ->> 'context_changed', 'false', 'nothing changed since the confirmation');
select is((select purchase_order || '|' || status from public.standalone_invoice_drafts
            where origin_order_id = current_setting('o.a')::uuid), 'PO-12|draft',
  'the invoice draft names the order and carries the customer''s reference as the purchase order');
select is(pg_temp.books(), current_setting('t.books'), 'preparing writes no invoice, entry or number');
select is(pg_temp.as_user(1, format($s$select public.issue_standalone_invoice_v1(%L, %L, %s, gen_random_uuid())::text$s$,
  pg_temp.u(101), current_setting('p.a')::jsonb ->> 'draft_id', current_setting('p.a')::jsonb ->> 'draft_revision')),
  'ERR DKQ09', 'the order''s invoice draft is not issued around the order');
select is(pg_temp.as_user(1, format($s$select public.set_document_payment_terms_v1(%L, 'invoice_draft', %L, %L)::text$s$,
  pg_temp.u(101), current_setting('p.a')::jsonb ->> 'draft_id', pg_temp.u(402))), 'ERR DKQ09',
  'nor are its terms changed around the order');
select is(pg_temp.invoice(1, current_setting('o.a'), (current_setting('p.a')::jsonb ->> 'draft_revision')::int + 1,
  gen_random_uuid()::text), 'ERR DKQ02', 'a stale draft revision is refused');

-- ── invoiced once ──
select set_config('i.a', pg_temp.invoice(1, current_setting('o.a'), (current_setting('p.a')::jsonb ->> 'draft_revision')::int,
  '00000000-0000-4000-8000-000046250001'), false);
select ok(current_setting('i.a')::jsonb ->> 'invoice_id' is not null, 'the issuer invoices the order');
select set_config('t.after', pg_temp.books(), false);
select is(split_part(current_setting('t.after'), '|', 1)::int, split_part(current_setting('t.books'), '|', 1)::int + 1,
  'one invoice was issued');
select is(pg_temp.invoice(2, current_setting('o.a'), (current_setting('p.a')::jsonb ->> 'draft_revision')::int,
  gen_random_uuid()::text)::jsonb ->> 'invoice_id', current_setting('i.a')::jsonb ->> 'invoice_id',
  'a second issuer with another request gets the same invoice');
select is(pg_temp.invoice(1, current_setting('o.a'), (current_setting('p.a')::jsonb ->> 'draft_revision')::int,
  '00000000-0000-4000-8000-000046250001')::jsonb ->> 'replayed', 'true', 'a lost answer asked again answers it');
select is(pg_temp.books(), current_setting('t.after'), 'the books moved once: no second invoice, entry or number');
select is((select status from public.customer_orders where id = current_setting('o.a')::uuid), 'invoiced',
  'the order is invoiced');
select is(pg_temp.as_user(1, format($s$select public.customer_order_v1(%L, %L) #>> '{invoicing,invoice_id}'$s$,
  pg_temp.u(101), current_setting('o.a'))), current_setting('i.a')::jsonb ->> 'invoice_id', 'the order names its invoice');
select is(pg_temp.prepare(1, current_setting('o.a')), 'ERR DKQ03', 'an invoiced order is not prepared again');
select is(pg_temp.as_user(1, format($s$select public.cancel_customer_order_v1(%L, %L, 'late')::text$s$,
  pg_temp.u(101), current_setting('o.a'))), 'ERR DKQ03', 'an invoiced order is not cancelled');
select is(pg_temp.err(format($s$update public.customer_order_invoicings set line_map = '[]' where order_id = %L$s$,
  current_setting('o.a'))), 'DKQ05', 'an invoicing never changes');

-- ── the quote behind the order ──
do $quote$
declare v_p jsonb;
begin
  v_p := pg_temp.prepare(1, current_setting('o.c'))::jsonb;
  perform set_config('i.c', pg_temp.invoice(1, current_setting('o.c'), (v_p ->> 'draft_revision')::int,
    gen_random_uuid()::text), false);
end $quote$;
select is((select status from public.customer_quotes where id = current_setting('q.c')::uuid), 'converted',
  'the quote behind the order is converted when the order is invoiced');
select is(pg_temp.as_user(1, format($s$select public.customer_quote_v1(%L, %L) #>> '{conversion,invoice_id}'$s$,
  pg_temp.u(101), current_setting('q.c'))), current_setting('i.c')::jsonb ->> 'invoice_id',
  'and names the order''s invoice as its one initial invoice');
select is(pg_temp.as_user(1, format($s$select public.prepare_quote_conversion_v1(%L, %L, pg_temp.today(), pg_temp.today() + 7)::text$s$,
  pg_temp.u(101), current_setting('q.c'))), 'ERR DKQ03', 'the quote is not invoiced a second time');

-- ── the order's terms ──
select is(pg_temp.as_user(1, format($s$select public.set_document_payment_terms_v1(%L, 'order', %L, %L)::text$s$,
  pg_temp.u(101), current_setting('o.f'), pg_temp.u(402)))::jsonb ->> 'payment_term_profile_id', pg_temp.u(402)::text,
  'a draft order names a profile of the business');
select ok(pg_temp.as_user(1, format($s$select public.confirm_customer_order_v1(%L, %L, 1, 1)::text$s$,
  pg_temp.u(101), current_setting('o.f'))) not like 'ERR %', 'it is confirmed');
select is(pg_temp.as_user(1, format($s$select public.set_document_payment_terms_v1(%L, 'order', %L, %L)::text$s$,
  pg_temp.u(101), current_setting('o.f'), pg_temp.u(401))), 'ERR DKQ05', 'a confirmed revision keeps its terms');
select set_config('p.f', pg_temp.prepare(1, current_setting('o.f')), false);
select is((select payment_term_profile_id from public.standalone_invoice_drafts
            where origin_order_id = current_setting('o.f')::uuid), pg_temp.u(402),
  'the order''s invoice takes the order''s terms');

-- ── the orders go with their business ──
do $other$
declare v_customer text;
begin
  v_customer := pg_temp.as_user(4, format(
    $s$select public.billing_customer_create_v1(%L, '{"company": "Atelier Nord", "street": "2 rue du Port", "postal_code": "34120", "city": "Pezenas", "country_code": "FR", "vat_id": "FR12345678901"}'::jsonb, 'business')::text$s$,
    pg_temp.u(102)));
  perform set_config('o.x', pg_temp.order_of(4, 102, v_customer, false), false);
end $other$;
-- the confirmation's own answer, so a refusal shows its code
select set_config('c.x', pg_temp.as_user(4, format('select public.confirm_customer_order_v1(%L, %L, 1, 1)::text',
  pg_temp.u(102), current_setting('o.x'))), false);
select ok(current_setting('c.x') not like 'ERR%', 'the other business confirms its order: ' || current_setting('c.x'));
select is((select status from public.customer_orders where id = current_setting('o.x')::uuid), 'confirmed',
  'another business holds a confirmed order');
alter table public.members disable trigger members_protect_last_owner;  -- as 490: the business goes with its last owner
select lives_ok(format($s$delete from public.workspaces where id = %L$s$, pg_temp.u(102)),
  'a business with a confirmed order can be deleted');
select is((select (select count(*) from public.customer_orders where workspace_id = pg_temp.u(102))
            + (select count(*) from public.customer_order_revisions where workspace_id = pg_temp.u(102)))::int, 0,
  'its orders and their revisions went with it');

select * from finish();
rollback;
