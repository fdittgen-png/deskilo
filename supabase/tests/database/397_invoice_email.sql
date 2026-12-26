-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #3673 (0730): an issued invoice leaves by e-mail once; "send again" is
-- its own deliberate attempt, only after the first left. Only a native
-- session of someone who issues invoices opens an attempt or reads the
-- invoice page's state, and a replay is checked against those rights
-- first. A voided invoice is never e-mailed; no attempt opens while one has
-- no outcome; an old pending attempt is never sent again. An e-mailed
-- invoice adds no event and no push. The sender may be set when only
-- invoices by e-mail are on. From the test side of a business an invoice, a
-- reminder and an order go to whoever sends them; an attempt already begun
-- keeps its address when the business changes its side. The address is the
-- one of the billing record, then of the account, then of the managed
-- identity; one that cannot be an address is named, never passed over.
-- Rolled back.
begin;
select plan(42);

do $seed$
declare ws uuid := '00000000-0000-4000-8000-0000036731b1';
begin
  insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
  select ('00000000-0000-4000-8000-000003673' || s)::uuid, '00000000-0000-0000-0000-000000000000', 'authenticated',
         'authenticated', s || '@invoice.test', '', now(), now(), now()
    from unnest(array['1a1', '1a2', '1a3']) s;
  insert into public.profiles (id, email) values
    ('00000000-0000-4000-8000-0000036731a1', 'a1@invoice.test'),
    ('00000000-0000-4000-8000-0000036731a2', 'a2@invoice.test'),
    ('00000000-0000-4000-8000-0000036731a3', '')
  on conflict (id) do update set email = excluded.email;
  insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, environment, feature_flags, dunning_rules)
  values (ws, 'Invoice', 'FR', 'EUR', 'Europe/Paris', '00000000-0000-4000-8000-0000036731a1', 'prod',
          '{"moneyTab": true, "invoicing": true, "invoiceEmail": false, "purchaseOrders": false, "reminderEmail": false}',
          '{"levels": 3, "first_after_days": 1, "between_days": 14, "automatic": false}');
  insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values
    ('00000000-0000-4000-8000-0000036731c1', ws, '00000000-0000-4000-8000-0000036731a1', true, true, 'active'),
    ('00000000-0000-4000-8000-0000036731c2', ws, '00000000-0000-4000-8000-0000036731a2', false, false, 'active'),
    ('00000000-0000-4000-8000-0000036731c3', ws, '00000000-0000-4000-8000-0000036731a3', false, false, 'active');
  -- f1, f2, f4 to a member with an address; f3 to one without; f5 voided.
  insert into public.invoices (id, workspace_id, member_id, issuer_member_id, number, title, lines, total_cents,
                               currency, member_name, workspace_name, issuer_name, signature, issued_at)
  select ('00000000-0000-4000-8000-0000036731' || k)::uuid, ws,
         case when k = 'f3' then '00000000-0000-4000-8000-0000036731c3'::uuid
              else '00000000-0000-4000-8000-0000036731c2'::uuid end,
         '00000000-0000-4000-8000-0000036731c1', 'IE-' || k, 'T', '[]'::jsonb, 12000, 'EUR', 'A', 'Invoice',
         'Owner', 'sig', now() - interval '5 days'
    from unnest(array['f1', 'f2', 'f3', 'f4', 'f5', 'f6', 'f7', 'f8', 'f9']) k;
  alter table public.invoices disable trigger user;
  update public.invoices set voided_at = now() where id = '00000000-0000-4000-8000-0000036731f5';
  alter table public.invoices enable trigger user;
  perform set_config('t.sent', 'fixture_key_729001', false);
end;
$seed$;

create or replace function pg_temp.as_user(p_user text, p_sql text, p_delegated boolean default false)
returns text language plpgsql as $f$
declare v text;
begin
  perform set_config('request.jwt.claims', (case when p_delegated
    then json_build_object('sub', '00000000-0000-4000-8000-000003673' || p_user, 'role', 'authenticated', 'client_id', 'delegated')
    else json_build_object('sub', '00000000-0000-4000-8000-000003673' || p_user, 'role', 'authenticated') end)::text, true);
  set local role authenticated;
  execute p_sql into v;
  reset role;
  return coalesce(v, 'null');
exception when others then
  reset role;
  return 'ERROR: ' || sqlerrm;
end
$f$;
create or replace function pg_temp.j(p text) returns jsonb language plpgsql as $f$
begin
  return p::jsonb;
exception when others then
  return jsonb_build_object('state', p, 'reason', p, 'kind', p, 'error', p, 'available', false);
end
$f$;
create or replace function pg_temp.begin_(p_user text, p_invoice text, p_kind text, p_attempt text,
                                          p_delegated boolean default false) returns text language sql as $f$
  select pg_temp.as_user(p_user, format(
    'select public.begin_invoice_email_v1(''00000000-0000-4000-8000-0000036731b1'', %L, %L, ''fr'', %L)::text',
    '00000000-0000-4000-8000-0000036731' || p_invoice, p_kind, '00000000-0000-4000-8000-0000036731e' || p_attempt),
    p_delegated)
$f$;
create or replace function pg_temp.state_(p_user text, p_invoice text, p_delegated boolean default false)
returns jsonb language sql as $f$
  select pg_temp.j(pg_temp.as_user(p_user, format(
    'select public.invoice_email_state_v1(''00000000-0000-4000-8000-0000036731b1'', %L)::text',
    '00000000-0000-4000-8000-0000036731' || p_invoice), p_delegated))
$f$;
create or replace function pg_temp.finish(p_attempt text, p_outcome text) returns text language plpgsql as $f$
begin
  return public.finish_invoice_email(('00000000-0000-4000-8000-0000036731e' || p_attempt)::uuid,
                                     p_outcome, case when p_outcome = 'accepted' then 'prov-' || p_attempt else '' end,
                                     case when p_outcome = 'refused' then 'provider_422' else '' end)::text;
exception when others then
  return 'ERROR: ' || sqlerrm;
end
$f$;
create or replace function pg_temp.events() returns int language sql as $f$
  select count(*)::int from public.events where workspace_id = '00000000-0000-4000-8000-0000036731b1'
$f$;

-- ── who may ask, and when ───────────────────────────────────────────
select is(pg_temp.begin_('1a1', 'f1', 'first', '1'), 'ERROR: invoices by e-mail are off in this space',
          'with the feature off, nothing is e-mailed');
update public.workspaces set feature_flags = feature_flags || '{"invoiceEmail": true}'
 where id = '00000000-0000-4000-8000-0000036731b1';
select is(pg_temp.as_user('1a1', format(
            'select (public.save_business_mail_sender_v1(''00000000-0000-4000-8000-0000036731b1'', ''billing@invoice.test'', ''Invoice'', %L, null) ->> ''sender_email'')',
            current_setting('t.sent'))),
          'billing@invoice.test', 'with invoices by e-mail alone on, the billing manager sets the sender');
select ok(pg_temp.state_('1a2', 'f1') ->> 'error' = 'ERROR: not allowed'
          and pg_temp.state_('1a1', 'f1', true) ->> 'error' = 'ERROR: not allowed',
          'the invoice page''s read answers neither a member who issues no invoices nor an assistant');
select ok((pg_temp.state_('1a1', 'f1') ->> 'available')::boolean
          and pg_temp.state_('1a1', 'f1') ->> 'recipient' = 'a2@invoice.test'
          and pg_temp.state_('1a1', 'f3') ->> 'reason' = 'no_address'
          and pg_temp.state_('1a1', 'f5') ->> 'reason' = 'voided',
          'it says to whom, or why not: no address, voided');
select is(pg_temp.begin_('1a1', 'f5', 'first', '1'), 'ERROR: a voided invoice is not e-mailed', 'a voided invoice is refused');
select is(pg_temp.begin_('1a1', 'f1', 'resend', '1'), 'ERROR: this invoice was not e-mailed yet',
          '"send again" needs a first e-mail that left');

-- ── the first e-mail, its replay, the fence ─────────────────────────
select ok(pg_temp.j(pg_temp.begin_('1a1', 'f1', 'first', '1')) ->> 'opened' = 'true'
          and pg_temp.j(pg_temp.begin_('1a1', 'f1', 'first', '1')) ->> 'opened' = 'false'
          and pg_temp.j(pg_temp.begin_('1a1', 'f1', 'first', '1')) ->> 'sendable' = 'true',
          'the issuer opens the first e-mail; the same id replays it, still sendable while young');
select is(pg_temp.begin_('1a2', 'f1', 'first', '1'), 'ERROR: not allowed',
          'a member who issues no invoices learns nothing from a known attempt id');
select is(pg_temp.begin_('1a1', 'f1', 'first', '2'),
          'ERROR: an earlier e-mail of this invoice has no confirmed outcome: check before sending again',
          'no second attempt while one has no outcome');
select is(has_function_privilege('authenticated', 'public.finish_invoice_email(uuid,text,text,text)', 'execute'),
          false, 'only the service role records an answer');
do $s$ begin perform set_config('t.before', pg_temp.events()::text, false); end $s$;
select ok(pg_temp.j(pg_temp.finish('1', 'accepted')) ->> 'state' = 'accepted'
          and pg_temp.events() = current_setting('t.before')::int,
          'the provider''s acceptance is recorded, with no event and no push');
select is(pg_temp.begin_('1a1', 'f1', 'first', '3'), 'ERROR: this invoice was already e-mailed: send it again deliberately',
          'the first e-mail leaves once');
select throws_ok($$insert into public.invoice_email_sends (id, workspace_id, invoice_id, kind, state, recipient, language, actor_member_id)
                   select gen_random_uuid(), workspace_id, invoice_id, 'first', 'accepted', recipient, language, actor_member_id
                     from public.invoice_email_sends where id = '00000000-0000-4000-8000-0000036731e1'$$,
                 '23505', null, 'a second first e-mail of the same invoice cannot exist');

-- ── send again, refused, unconfirmed, old pending ───────────────────
do $s$ begin
  perform set_config('t.r', pg_temp.j(pg_temp.begin_('1a1', 'f1', 'resend', '4')) ->> 'kind', false);
  perform pg_temp.finish('4', 'accepted');
end $s$;
select ok(current_setting('t.r') = 'resend'
          and jsonb_array_length(pg_temp.state_('1a1', 'f1') -> 'sends') = 2
          and (select count(*) from jsonb_array_elements(pg_temp.state_('1a1', 'f1') -> 'sends') e
                where e ->> 'kind' = 'resend' and e ->> 'state' = 'accepted') = 1,
          '"send again" is its own attempt and row');
do $s$ begin
  perform pg_temp.begin_('1a1', 'f2', 'first', '5');
  perform pg_temp.finish('5', 'refused');
end $s$;
select is(pg_temp.j(pg_temp.begin_('1a1', 'f2', 'first', '6')) ->> 'state', 'pending',
          'a refused first e-mail left nothing: the first can go again');
do $s$ begin
  perform pg_temp.begin_('1a1', 'f4', 'first', '7');
  perform pg_temp.finish('7', 'unconfirmed');
  perform set_config('t.d', pg_temp.as_user('1a1', $q$select public.resolve_invoice_email_v1('00000000-0000-4000-8000-0000036731b1', '00000000-0000-4000-8000-0000036731e7', true) ->> 'state'$q$), false);
end $s$;
select is(current_setting('t.d'), 'delivered', 'an unconfirmed e-mail is decided by the issuer');
alter table public.invoice_email_sends disable trigger zz_system_columns_stamp;
update public.invoice_email_sends set created_datetime = now() - interval '20 minutes'
 where id = '00000000-0000-4000-8000-0000036731e6';
alter table public.invoice_email_sends enable trigger zz_system_columns_stamp;
select is(pg_temp.j(pg_temp.begin_('1a1', 'f2', 'first', '6')) ->> 'sendable', 'false',
          'an old pending attempt is never sent again: its replay says so');

-- ── from the test side everything comes back to whoever sends it ────
create or replace function pg_temp.side(p_environment text) returns void language sql as $f$
  update public.workspaces set environment = p_environment where id = '00000000-0000-4000-8000-0000036731b1'
$f$;
-- to whom an answered attempt goes, and whether that replaced the address of the customer or supplier
create or replace function pg_temp.goes(p text) returns text language sql as $f$
  select coalesce(pg_temp.j(p) ->> 'error', concat_ws(' ', pg_temp.j(p) ->> 'recipient', pg_temp.j(p) ->> 'recipient_replaced'))
$f$;
select is(pg_temp.goes(pg_temp.begin_('1a1', 'f6', 'first', 'a')), 'a2@invoice.test false',
          'from the live side the invoice goes to its customer');
select pg_temp.side('dev');
-- 1a1@ is the address this person signs in with; the address on their profile is another
select is(pg_temp.goes(pg_temp.begin_('1a1', 'f7', 'first', 'b')), '1a1@invoice.test true',
          'from the test side the same kind of invoice goes to whoever sends it, and the answer says so');
select is(pg_temp.goes(pg_temp.begin_('1a1', 'f6', 'first', 'a')), 'a2@invoice.test false',
          'an e-mail begun on the live side keeps its address when the business becomes a test side');
select is(pg_temp.begin_('1a1', 'f3', 'first', 'c'), 'ERROR: the customer has no e-mail address on file',
          'practice shows what live would do: a customer without an address is refused there too');
select pg_temp.side('prod');
select is(pg_temp.goes(pg_temp.begin_('1a1', 'f7', 'first', 'b')), '1a1@invoice.test true',
          'an e-mail begun on the test side keeps its address and its mark when the business goes live');
do $s$ begin perform pg_temp.finish('b', 'accepted'); end $s$;
select is(pg_temp.goes(pg_temp.begin_('1a1', 'f7', 'resend', 'd')), 'a2@invoice.test false',
          'and the next one goes to the customer');

-- ── which address of the customer ───────────────────────────────────
-- c4 only a billing record, c5 an account and a billing record, c6 a billing record without an address, c7 a managed
-- identity, c8 a billing record with half an address beside a good account, c9 one with a line break, ca a managed
-- identity with half an address; invoice 9x belongs to customer cx. d4 is c5's person in another business.
do $s$
declare
  ws constant uuid := '00000000-0000-4000-8000-0000036731b1';
  other constant uuid := '00000000-0000-4000-8000-0000036731b2';
  base constant text := '00000000-0000-4000-8000-0000036731';
begin
  -- the seed is nobody's session: the last caller above is no member of the other business
  perform set_config('request.jwt.claims', '', true);
  insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
  select (base || s)::uuid, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', s || '@login.test', '',
         now(), now(), now() from unnest(array['a5', 'a6', 'a8']) s;
  insert into public.profiles (id, email) select (base || s)::uuid, s || '@invoice.test' from unnest(array['a5', 'a6', 'a8']) s
  on conflict (id) do update set email = excluded.email;
  insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, environment)
  values (other, 'Other', 'FR', 'EUR', 'Europe/Paris', (base || 'a1')::uuid, 'prod');
  insert into public.members (id, workspace_id, user_id, status, origin, subscription_pct, overage_policy, managed_name, joined_at)
  select (base || c.id)::uuid, c.ws, (base || c.account)::uuid, c.status, c.origin, 0, 'blocked', 'Customer ' || c.id, now()
    from (values ('c4', ws, null, 'customer', 'delegated'), ('c5', ws, 'a5', 'active', 'invited'),
                 ('c6', ws, 'a6', 'active', 'invited'), ('c7', ws, null, 'active', 'delegated'),
                 ('c8', ws, 'a8', 'active', 'invited'), ('c9', ws, null, 'customer', 'delegated'),
                 ('ca', ws, null, 'active', 'delegated'), ('d4', other, 'a5', 'active', 'invited'))
         c(id, ws, account, status, origin);
  insert into public.billing_parties (member_id, workspace_id, company, email)
  select (base || b.id)::uuid, b.ws, 'Company ' || b.id, b.email
    from (values ('c4', ws, 'billing@company.test'), ('c5', ws, 'office@company.test'), ('c6', ws, '  '), ('c8', ws, 'anna@'),
                 ('c9', ws, 'x@company.test' || chr(10) || 'Bcc: y@company.test'), ('d4', other, 'office@other.test'))
         b(id, ws, email);
  insert into public.managed_identities (member_id, workspace_id, identity) values
    ((base || 'c7')::uuid, ws, '{"last_name": "Managed", "email": "managed@invoice.test"}'),
    ((base || 'ca')::uuid, ws, '{"last_name": "Half", "email": "half@invoice"}');
  insert into public.invoices (id, workspace_id, member_id, issuer_member_id, number, title, lines, total_cents,
                               currency, member_name, workspace_name, issuer_name, signature, issued_at)
  select (base || '9' || k)::uuid, ws, (base || 'c' || k)::uuid, (base || 'c1')::uuid, 'IE-9' || k, 'T', '[]'::jsonb, 12000,
         'EUR', 'A', 'Invoice', 'Owner', 'sig', now() - interval '5 days'
    from unnest(array['4', '5', '6', '7', '8', '9', 'a']) k;
  -- a second invoice of the customer without an account, for the test side
  insert into public.invoices (id, workspace_id, member_id, issuer_member_id, number, title, lines, total_cents,
                               currency, member_name, workspace_name, issuer_name, signature, issued_at)
  values ((base || '9b')::uuid, ws, (base || 'c4')::uuid, (base || 'c1')::uuid, 'IE-9b', 'T', '[]'::jsonb, 12000,
          'EUR', 'A', 'Invoice', 'Owner', 'sig', now() - interval '5 days');
  insert into public.invoices (id, workspace_id, member_id, issuer_member_id, number, title, lines, total_cents,
                               currency, member_name, workspace_name, issuer_name, signature, issued_at)
  values ((base || 'd9')::uuid, other, (base || 'd4')::uuid, (base || 'd4')::uuid, 'OT-1', 'T', '[]'::jsonb, 12000,
          'EUR', 'A', 'Other', 'Owner', 'sig', now() - interval '5 days');
end $s$;
-- what the invoice page reads: may it leave, to whom, why not, and what is typed instead of an address
create or replace function pg_temp.page(p_invoice text) returns text language sql as $f$
  select concat_ws('|', s ->> 'available', s ->> 'recipient', s ->> 'reason', coalesce(s ->> 'address_problem', 'no key'))
    from pg_temp.state_('1a1', p_invoice) s
$f$;
-- an attempt with ids of its own
create or replace function pg_temp.open_(p_invoice text, p_kind text, p_attempt text) returns text language sql as $f$
  select pg_temp.as_user('1a1', format(
    'select public.begin_invoice_email_v1(''00000000-0000-4000-8000-0000036731b1'', %L, %L, ''fr'', %L)::text',
    '00000000-0000-4000-8000-0000036731' || p_invoice, p_kind, '00000000-0000-4000-8000-0000036734e' || p_attempt))
$f$;
select is(pg_temp.page('94') || ', ' || pg_temp.goes(pg_temp.open_('94', 'first', '1')),
          'true|billing@company.test||, billing@company.test false',
          'an invoice to a customer without an account goes to the address of the billing record');
select is(pg_temp.page('f1'), 'true|a2@invoice.test||', 'only an account: the address of the account');
select is(pg_temp.page('95'), 'true|office@company.test||', 'an account and a billing record: the address entered for invoices');
select is(pg_temp.page('96'), 'true|a6@invoice.test||', 'a billing record without an address: the one of the account');
select is(pg_temp.page('97') || ', ' || pg_temp.goes(pg_temp.open_('97', 'first', '2')),
          'true|managed@invoice.test||, managed@invoice.test false', 'no account: the address the business keeps for the member');
select is(pg_temp.page('98') || ', ' || pg_temp.open_('98', 'first', '3'),
          'false||no_address|anna@, ERROR: the customer has no e-mail address on file',
          'half an address is named and nothing leaves, least of all to the account behind it');
select is(pg_temp.page('99') || ', ' || pg_temp.open_('99', 'first', '3'),
          'false||no_address|x@company.test' || chr(10) || 'Bcc: y@company.test, ERROR: the customer has no e-mail address on file',
          'an address with a line break is none');
select is(pg_temp.page('9a'), 'false||no_address|half@invoice', 'nor is half an address the business keeps for a member');
select is(pg_temp.page('f3'), 'false||no_address|', 'where nothing is typed, nothing is named');
select is(pg_temp.page('d9') || ', ' || public.invoice_customer_email('00000000-0000-4000-8000-0000036731d9'),
          'false|ERROR: unknown invoice|no key, office@other.test',
          'the same person in another business: its invoice is not told here, and each business writes to its own record');

-- an invoice sent before keeps its address, and "send again" reads the one of today
do $s$ begin perform public.finish_invoice_email('00000000-0000-4000-8000-0000036734e1', 'accepted', 'prov-94', ''); end $s$;
update public.billing_parties set email = 'new@company.test' where member_id = '00000000-0000-4000-8000-0000036731c4';
select is(pg_temp.goes(pg_temp.open_('94', 'resend', '4')) || ', ' || pg_temp.goes(pg_temp.open_('94', 'first', '1')),
          'new@company.test false, billing@company.test false',
          'an e-mail that left keeps the address it went to; "send again" goes to the one of today');
select pg_temp.side('dev');
select is(pg_temp.goes(pg_temp.open_('95', 'first', '5')) || ', ' || pg_temp.goes(pg_temp.open_('9b', 'first', '6'))
          || ', ' || pg_temp.open_('99', 'first', '7'),
          '1a1@invoice.test true, 1a1@invoice.test true, ERROR: the customer has no e-mail address on file',
          'from the test side it goes to whoever sends it, also for a customer without an account');
select pg_temp.side('prod');

-- the reminder, and the order to a supplier
create or replace function pg_temp.remind(p_invoice text, p_attempt text) returns text language sql as $f$
  select pg_temp.as_user('1a1', format(
    'select public.begin_reminder_email_v1(''00000000-0000-4000-8000-0000036731b1'', %L, 1, ''fr'', %L)::text',
    '00000000-0000-4000-8000-0000036731' || p_invoice, '00000000-0000-4000-8000-0000036732e' || p_attempt))
$f$;
create or replace function pg_temp.order_(p_attempt text) returns text language plpgsql as $f$
declare v_order jsonb;
begin
  v_order := pg_temp.as_user('1a1', format('select public.save_purchase_order_v1(%L, %L, 0, %L::jsonb)::text',
    '00000000-0000-4000-8000-0000036731b1', gen_random_uuid(), jsonb_build_object(
      'supplier_id', '00000000-0000-4000-8000-0000036731d1', 'recipient_email', 'orders@supplier.test',
      'lines', jsonb_build_array(jsonb_build_object('description', 'Paper', 'quantity', 2, 'unit_price_cents', 500)))))::jsonb;
  perform set_config('t.order', format('select public.begin_purchase_order_send_v1(%L, %L, %s, %L)::text',
    '00000000-0000-4000-8000-0000036731b1', v_order ->> 'id', v_order ->> 'revision',
    '00000000-0000-4000-8000-0000036733e' || p_attempt), false);
  return pg_temp.as_user('1a1', current_setting('t.order'));
end
$f$;
update public.workspaces
   set feature_flags = feature_flags || '{"dunning": true, "paymentReminders": true, "reminderEmail": true, "services": true, "purchases": true, "purchaseOrders": true}'
 where id = '00000000-0000-4000-8000-0000036731b1';
insert into public.suppliers (id, workspace_id, supplier_number, name, status) values
  ('00000000-0000-4000-8000-0000036731d1', '00000000-0000-4000-8000-0000036731b1', '1', 'Alpha', 'active');
select is(pg_temp.goes(pg_temp.remind('f8', '1')), 'a2@invoice.test false', 'from the live side a reminder goes to the customer');
select is(pg_temp.goes(pg_temp.order_('1')), 'orders@supplier.test false', 'and an order to the supplier');
select pg_temp.side('dev');
select is(pg_temp.goes(pg_temp.remind('f9', '2')), '1a1@invoice.test true', 'from the test side a reminder goes to whoever sends it');
select is(pg_temp.goes(pg_temp.order_('2')), '1a1@invoice.test true', 'and so does an order');
select pg_temp.side('prod');
select is(pg_temp.goes(pg_temp.remind('f9', '2')) || ', ' || pg_temp.goes(pg_temp.as_user('1a1', current_setting('t.order'))),
          '1a1@invoice.test true, 1a1@invoice.test true', 'both keep it when the business goes live before they are repeated');

-- somebody who signs in without an address
select pg_temp.side('dev');
update auth.users set email = null where id = '00000000-0000-4000-8000-0000036731a1';
select is(pg_temp.begin_('1a1', 'f4', 'resend', 'f'), 'ERROR: the customer has no e-mail address on file',
          'without an address of their own nothing leaves, least of all to the customer');
select is(pg_temp.order_('3'), 'ERROR: the order names no address to e-mail it to', 'nor does an order');

select * from finish();
rollback;
