-- SPDX-License-Identifier: AGPL-3.0-or-later
-- An accepted quote is set aside with a reason (1566), as the real roles: allowed while nothing made from it stands, refused with an
-- order, an invoice, an unfinished invoice, a deposit, a delivery or a service, allowed again when that is gone; a second press answers
-- the same; no order, invoice or deposit comes out of it afterwards. The quote a linked business accepted is in 1004. Rolled back.
begin;
select plan(35);

create function pg_temp.u(n int) returns uuid language sql as $$
  select ('00000000-0000-4000-8000-00005451' || lpad(n::text, 4, '0'))::uuid;
$$;
create function pg_temp.today() returns date language sql stable security definer as $$
  select public.workspace_today(pg_temp.u(101))
$$;
-- noon of a day in the month before, whatever the hour and the day this runs
create function pg_temp.last_month() returns timestamptz language sql as $$
  select (date_trunc('month', pg_temp.today()::timestamp) - interval '10 days' + interval '12 hours') at time zone 'Europe/Paris'
$$;
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'quoteaside' || n || '@example.test', '', now(), now(), now() from generate_series(1, 4) n;
-- 1 owner and issuer in 101 (France), 3 a coworker there, 4 owner of 102 (Germany, where no deposit invoice is known)
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address, role_permissions)
values (pg_temp.u(101), 'Quote deposit', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
        '{"invoicing": true, "standaloneInvoicing": true, "billingCustomers": true, "customerQuotes": true, "salesOrders": true, "invoiceCreditNotes": true}',
        'vat_registered', 'FR40303265045', '30326504500014', '4 avenue de Castelnau', 'Pézenas', '34120',
        '4 avenue de Castelnau, 34120 Pézenas',
        '{"admin": ["issueInvoices", "viewFinances"], "member": ["makeReservations"]}'),
       (pg_temp.u(102), 'Angebot', 'IT', 'EUR', 'Europe/Rome', pg_temp.u(4),
        '{"invoicing": true, "standaloneInvoicing": true, "billingCustomers": true, "customerQuotes": true}',
        'vat_registered', 'DE136695976', '30326504500014', 'Hauptstr. 1', 'Berlin', '10115', 'Hauptstr. 1, 10115 Berlin', '{}');
update public.workspaces set vat_regime_confirmed_at = now() where id in (pg_temp.u(101), pg_temp.u(102));
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
values (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
       (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, false, 'active', '2026-01-01'),
       (pg_temp.u(204), pg_temp.u(102), pg_temp.u(4), true, true, 'active', '2026-01-01');
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, active, valid_from)
values (pg_temp.u(301), pg_temp.u(101), 'Normal 20 %', 20, 'S', true, true, '2000-01-01'),
       (pg_temp.u(302), pg_temp.u(101), 'Reduced 5.5 %', 5.5, 'S', false, true, '2000-01-01'),
       (pg_temp.u(303), pg_temp.u(102), 'Normal 19 %', 19, 'S', true, true, '2000-01-01')
on conflict do nothing;

-- one command as user n: its answer, or ERR with the state and the detail
create function pg_temp.as_user(n int, p_sql text) returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(n), 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  execute p_sql into v;
  execute 'reset role';
  return coalesce(nullif(v, ''), 'ok');
exception when others then
  get stacked diagnostics d = pg_exception_detail;
  execute 'reset role';
  return 'ERR ' || sqlstate || ' ' || coalesce(d, '');
end $f$;
create function pg_temp.line(p_price text, p_rate int, p_id int) returns jsonb language sql as $$
  select jsonb_build_object('line_id', pg_temp.u(p_id), 'description', 'Work', 'quantity', '1',
    'unit_price', p_price, 'basis', 'net', 'supply', 'general', 'base_quantity', '1', 'vat_rate_id', pg_temp.u(p_rate),
    'unit', jsonb_build_object('code', 'piece', 'label', 'pc', 'un_ece_code', 'H87'))
$$;
-- a quote of business ws with these lines, accepted unless it still waits for its answer
create function pg_temp.quote(n int, ws int, p_lines jsonb, p_accepted boolean default true) returns text language plpgsql as $f$
declare v_customer text; v_q text;
begin
  v_customer := pg_temp.as_user(n, format(
    $s$select public.billing_customer_create_v1(%L, %L::jsonb, 'business')::text$s$, pg_temp.u(ws),
    '{"company": "Atelier Lumi", "street": "1 rue du Port", "postal_code": "34120", "city": "Pezenas", "country_code": "FR", "vat_id": "FR12345678901"}'));
  v_q := pg_temp.as_user(n, format(
    $s$select public.save_customer_quote_draft_v1(%L, null, null, %L, null, null, 'BUYER-1', 'PO-77', '', %L::jsonb)::text$s$,
    pg_temp.u(ws), v_customer, p_lines::text))::jsonb ->> 'quote_id';
  perform pg_temp.as_user(n, format($s$select public.send_customer_quote_v1(%L, %L, 1, 1)::text$s$, pg_temp.u(ws), v_q));
  if not p_accepted then return v_q; end if;
  perform pg_temp.as_user(n, format(
    $s$select public.record_customer_quote_decision_v1(%L, %L, 1, 'accepted', pg_temp.today(), 'email', 'mail')::text$s$,
    pg_temp.u(ws), v_q));
  return v_q;
end $f$;
create function pg_temp.ask(n int, ws int, p_quote text, p_percent numeric, p_amount bigint) returns text language sql as $$
  select pg_temp.as_user(n, format($s$select public.prepare_quote_deposit_v1(%L, %L, %L, %L, pg_temp.today())::text$s$,
    pg_temp.u(ws), p_quote, p_percent, p_amount))
$$;
create function pg_temp.issue(p_quote text, p_revision text, p_request int) returns text language sql as $$
  select pg_temp.as_user(1, format($s$select public.issue_quote_deposit_v1(%L, %L, %L, %L)::text$s$,
    pg_temp.u(101), p_quote, p_revision, pg_temp.u(p_request)))
$$;
-- asked and issued in one step: the deposit invoice's id
create function pg_temp.deposit(p_quote text, p_percent numeric, p_amount bigint, p_request int) returns text language sql as $$
  select pg_temp.issue(p_quote, pg_temp.ask(1, 101, p_quote, p_percent, p_amount)::jsonb ->> 'draft_revision', p_request)::jsonb ->> 'invoice_id'
$$;
-- the whole of an invoice paid and confirmed on day [p_on], as the validator's confirmation leaves it
create function pg_temp.pay(p_invoice text, p_on timestamptz default now()) returns void language sql as $$
  insert into public.invoice_matches (workspace_id, invoice_id, paid_cents, resolution, status, matched_at)
  select i.workspace_id, i.id, i.total_cents, 'exact', 'confirmed', p_on from public.invoices i where i.id = p_invoice::uuid
$$;
create function pg_temp.credit(p_invoice text, p_quantity text, p_request int) returns text language sql as $$
  select pg_temp.as_user(1, format($s$select public.issue_invoice_credit_note_v1(%L, %L, %L, %L::jsonb)::text$s$,
    pg_temp.u(101), i.id, pg_temp.u(p_request),
    (select jsonb_agg(jsonb_build_object('line_id', l #>> '{commercial,line_id}', 'quantity', p_quantity)) from jsonb_array_elements(i.lines) l)))
    from public.invoices i where i.id = p_invoice::uuid
$$;
create function pg_temp.new_quote(p_accepted boolean default true) returns text language sql as $$
  select pg_temp.quote(1, 101, jsonb_build_array(jsonb_build_object('description', 'Linen apron', 'quantity', '3', 'unit_price', '40', 'basis', 'net',
    'supply', 'general', 'base_quantity', '1', 'vat_rate_id', pg_temp.u(301),
    'unit', jsonb_build_object('code', 'piece', 'label', 'pc', 'un_ece_code', 'C62'))), p_accepted)
$$;
create function pg_temp.aside(n int, p_quote text, p_reason text, p_drop boolean default false) returns text language sql as $$
  select pg_temp.as_user(n, format($s$select public.set_aside_customer_quote_v1(%L, %L, %L, %L)::text$s$, pg_temp.u(101), p_quote, p_reason, p_drop))
$$;
-- the word of the refusal and what stands in the way
create function pg_temp.kept(p_answer text) returns text language sql as $$
  select case when p_answer like 'ERR DKQ26 {%' then substr(p_answer, 11)::jsonb ->> 'reason' else p_answer end
$$;
create function pg_temp.of(p_quote text) returns jsonb language sql as $$
  select pg_temp.as_user(1, format($s$select public.customer_quote_v1(%L, %L)::text$s$, pg_temp.u(101), p_quote))::jsonb
$$;
create function pg_temp.order_of(p_quote text) returns text language sql as $$
  select pg_temp.as_user(1, format($s$select public.create_order_from_quote_v1(%L, %L)::text$s$, pg_temp.u(101), p_quote))
$$;
create function pg_temp.invoice_draft(p_quote text) returns text language sql as $$
  select pg_temp.as_user(1, format($s$select public.prepare_quote_conversion_v1(%L, %L, pg_temp.today(), pg_temp.today())::text$s$, pg_temp.u(101), p_quote))
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;

do $setup$ begin
  perform set_config('q.free', pg_temp.new_quote(), false);
  perform set_config('q.order', pg_temp.new_quote(), false);
  perform set_config('q.invoice', pg_temp.new_quote(), false);
  perform set_config('q.deposit', pg_temp.new_quote(), false);
  perform set_config('q.other', pg_temp.new_quote(), false);
end $setup$;

-- ── nothing was made from it ──
select is(pg_temp.of(current_setting('q.free')) -> 'set_aside', 'null'::jsonb, 'an accepted quote says that it was not set aside');
select is(pg_temp.aside(1, current_setting('q.free'), '   '), 'ERR DKQ06 {"field": "reason"}', 'without a reason nothing is set aside');
select is(pg_temp.aside(1, current_setting('q.free'), repeat('x', 501)), 'ERR DKQ06 {"field": "reason"}', 'nor with one of 501 characters');
select is(pg_temp.aside(3, current_setting('q.free'), 'Mine'), 'ERR P0001 ', 'a coworker sets no quote aside');
select ok(pg_temp.aside(4, current_setting('q.free'), 'Mine') like 'ERR %', 'nor does the owner of another business');
select is(pg_temp.as_user(4, format($s$select public.set_aside_customer_quote_v1(%L, %L, 'Mine')::text$s$, pg_temp.u(102), current_setting('q.free'))),
  'ERR DKQ01 ', 'who names the own business does not find the quote of another one');
select is(has_function_privilege('anon', 'public.set_aside_customer_quote_v1(uuid,uuid,text,boolean)', 'execute'), false, 'an anonymous caller cannot ask');
select is(has_function_privilege('authenticated', 'public.customer_quote_kept_by(public.customer_quotes)', 'execute'), false,
  'what stands in the way is asked through the refusal only');
select is(pg_temp.aside(1, current_setting('q.free'), ' The customer moved away ')::jsonb - 'at' - 'quote_id',
  '{"status": "cancelled", "reason": "The customer moved away", "replayed": false}', 'the issuer sets it aside with a reason');
select is(pg_temp.of(current_setting('q.free')) #>> '{set_aside,reason}', 'The customer moved away', 'the quote says why');
select ok(pg_temp.of(current_setting('q.free')) #>> '{set_aside,at}' is not null, 'and when');
select is(pg_temp.of(current_setting('q.free')) #>> '{decision,decision}', 'accepted', 'what the customer answered stays');
select is((select set_aside_by_member_id from public.customer_quotes where id = current_setting('q.free')::uuid), pg_temp.u(201),
  'the record keeps who did it');
select is(pg_temp.aside(1, current_setting('q.free'), 'Another reason')::jsonb - 'at' - 'quote_id',
  '{"status": "cancelled", "reason": "The customer moved away", "replayed": true}', 'a second press answers the first reason and changes nothing');
select ok(pg_temp.order_of(current_setting('q.free')) like 'ERR DKQ03%', 'it makes no order');
select ok(pg_temp.invoice_draft(current_setting('q.free')) like 'ERR DKQ03%', 'it makes no invoice');
select ok(pg_temp.ask(1, 101, current_setting('q.free'), 30, null) like 'ERR DKQ03%', 'no deposit is asked on it');

-- ── an order ──
do $$ begin perform set_config('o.id', pg_temp.order_of(current_setting('q.order'))::jsonb ->> 'order_id', false); end $$;
select is(pg_temp.kept(pg_temp.aside(1, current_setting('q.order'), 'Too late')), 'order', 'a draft order stands in the way');
do $$ begin perform pg_temp.as_user(1, format($s$select public.confirm_customer_order_v1(%L, %L, 1, 1)::text$s$, pg_temp.u(101), current_setting('o.id'))); end $$;
select is(substr(pg_temp.aside(1, current_setting('q.order'), 'Too late'), 11)::jsonb,
  (select jsonb_build_object('reason', 'order', 'order_id', o.id, 'reference', o.reference) from public.customer_orders o
    where o.id = current_setting('o.id')::uuid), 'so does a confirmed one, named by its number');
select is(pg_temp.kept(pg_temp.aside(1, current_setting('q.order'), 'Too late', true)), 'order', 'the choice about drafts removes no order');
do $$ begin perform pg_temp.as_user(1, format($s$select public.cancel_customer_order_v1(%L, %L, 'No longer wanted')::text$s$, pg_temp.u(101), current_setting('o.id'))); end $$;
select is(pg_temp.aside(1, current_setting('q.order'), 'The order was cancelled')::jsonb ->> 'replayed', 'false',
  'after the order was cancelled the quote is set aside');
select is(pg_temp.of(current_setting('q.order')) #>> '{order,status}', 'cancelled', 'and still names its cancelled order');

-- ── an invoice, unfinished and issued ──
do $$ begin perform set_config('d.invoice', pg_temp.invoice_draft(current_setting('q.invoice')), false);
  perform pg_temp.invoice_draft(current_setting('q.other')); end $$;
select is(pg_temp.kept(pg_temp.aside(1, current_setting('q.other'), 'Not needed')), 'draft', 'an unfinished invoice stands in the way');
select is((select count(*)::int from public.standalone_invoice_drafts where origin_quote_id = current_setting('q.other')::uuid), 1,
  'and a refusal leaves it as it is');
select is(pg_temp.aside(1, current_setting('q.other'), 'Not needed', true)::jsonb ->> 'status', 'cancelled',
  'it goes with the quote when the person says so');
select is((select count(*)::int from public.standalone_invoice_drafts where origin_quote_id = current_setting('q.other')::uuid), 0, 'and is gone');
select set_config('i.id', pg_temp.as_user(1, format($s$select public.convert_customer_quote_v1(%L, %L, %s, %L, %L)::text$s$, pg_temp.u(101),
  current_setting('q.invoice'), current_setting('d.invoice')::jsonb ->> 'draft_revision', pg_temp.u(901), null)), false) is not null as setup;
select is(substr(pg_temp.aside(1, current_setting('q.invoice'), 'Too late', true), 11)::jsonb ->> 'invoice_id',
  current_setting('i.id')::jsonb ->> 'invoice_id', 'an issued invoice stands in the way and is named');
select is(pg_temp.of(current_setting('q.invoice')) ->> 'status', 'converted', 'an invoiced quote stays as it is');

-- ── a deposit ──
do $$ begin perform set_config('i.deposit', pg_temp.deposit(current_setting('q.deposit'), 30, null, 902), false); end $$;
select is(substr(pg_temp.aside(1, current_setting('q.deposit'), 'Too late', true), 11)::jsonb - 'number',
  jsonb_build_object('reason', 'deposit', 'invoice_id', current_setting('i.deposit')), 'a deposit that was asked stands in the way');
do $$ begin perform pg_temp.pay(current_setting('i.deposit')); end $$;
select is(pg_temp.kept(pg_temp.aside(1, current_setting('q.deposit'), 'Too late')), 'deposit', 'so does one that was paid');
do $$ begin perform pg_temp.credit(current_setting('i.deposit'), '1', 903); end $$;
select is(pg_temp.aside(1, current_setting('q.deposit'), 'The deposit was given back')::jsonb ->> 'status', 'cancelled',
  'after its credit note the quote is set aside');

-- ── goods handed over and a service, straight from the quote ──
do $$ begin perform set_config('q.goods', pg_temp.new_quote(), false); perform set_config('q.service', pg_temp.new_quote(), false); end $$;
insert into public.goods_deliveries (workspace_id, source_kind, source_id, request_id, delivered_by_member_id)
values (pg_temp.u(101), 'quote', current_setting('q.goods')::uuid, gen_random_uuid(), pg_temp.u(201));
select is(pg_temp.kept(pg_temp.aside(1, current_setting('q.goods'), 'Too late')), 'delivery', 'goods that went out stand in the way');
insert into public.service_fulfilments (workspace_id, source_kind, source_id, source_line_id, subject_member_id, scope)
select pg_temp.u(101), 'quote', q.id, gen_random_uuid(), q.subject_member_id, '{}' from public.customer_quotes q where q.id = current_setting('q.service')::uuid;
select is(pg_temp.kept(pg_temp.aside(1, current_setting('q.service'), 'Too late')), 'service', 'so does a service that was begun');

-- ── what counts ──
-- one quote waits for its answer: it is the only one counted, so a quote set aside that counted would make it more
update public.workspaces set feature_flags = feature_flags || '{"workspaceOverview": true}' where id = pg_temp.u(101);
do $$ begin perform set_config('q.sent', pg_temp.new_quote(false), false); end $$;
-- the overview calls it for the person, who has no right to call it alone
select set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(1), 'role', 'authenticated')::text, true) is not null as setup;
select is(public.kpi_open_quotes(pg_temp.u(101), to_char(pg_temp.today(), 'YYYY-MM'), to_char(pg_temp.today(), 'YYYY-MM')) ->> 'value',
  '1', 'the figure of the open quotes counts the one that waits and none that was set aside');
select throws_ok(format($s$update public.customer_quotes set status = 'accepted' where id = %L$s$, current_setting('q.free')), '23514', null,
  'a quote set aside is never accepted again');
select * from finish();
rollback;
