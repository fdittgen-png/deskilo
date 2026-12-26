-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #3673 (0726): a payment reminder leaves by e-mail at most once per invoice
-- and level. Only a native session of someone who issues invoices opens an
-- attempt, with the feature on, the sender configured, the customer's
-- address on file and the level the rules give now; the same attempt id
-- replays it. Only the service role records the provider's answer:
-- accepted counts the reminder with its e-mail evidence, refused counts
-- nothing and frees the level, unconfirmed fences it until a person
-- decides. A replay is the issuer's only, and an old pending one is never
-- sent again. One level served is one reminder: a share or the sweep that
-- served the level while the e-mail had no outcome is not counted twice.
-- The reminder, the list of reminders and the invoice page name the same
-- address: the one of the billing record, then of the account, then of the
-- managed identity. Rolled back.
begin;
select plan(38);

do $seed$
declare ws uuid := '00000000-0000-4000-8000-0000003673b1';
begin
  insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
  select ('00000000-0000-4000-8000-0000003673' || s)::uuid, '00000000-0000-0000-0000-000000000000', 'authenticated',
         'authenticated', s || '@remind.test', '', now(), now(), now()
    from unnest(array['a1', 'a2', 'a3']) s;
  insert into public.profiles (id, email) values
    ('00000000-0000-4000-8000-0000003673a1', 'a1@remind.test'),
    ('00000000-0000-4000-8000-0000003673a2', 'a2@remind.test'),
    ('00000000-0000-4000-8000-0000003673a3', '')
  on conflict (id) do update set email = excluded.email;
  insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, environment, feature_flags, dunning_rules)
  values (ws, 'Remind', 'FR', 'EUR', 'Europe/Paris', '00000000-0000-4000-8000-0000003673a1', 'prod',
          '{"moneyTab": true, "invoicing": true, "dunning": true, "paymentReminders": true, "reminderEmail": false}',
          '{"levels": 3, "first_after_days": 30, "between_days": 14, "automatic": false}');
  insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values
    ('00000000-0000-4000-8000-0000003673c1', ws, '00000000-0000-4000-8000-0000003673a1', true, true, 'active'),
    ('00000000-0000-4000-8000-0000003673c2', ws, '00000000-0000-4000-8000-0000003673a2', false, false, 'active'),
    ('00000000-0000-4000-8000-0000003673c3', ws, '00000000-0000-4000-8000-0000003673a3', false, false, 'active');
  -- f3 is addressed to a member without an address; every other one to a member with one.
  insert into public.invoices (id, workspace_id, member_id, issuer_member_id, number, title, lines, total_cents,
                               currency, member_name, workspace_name, issuer_name, signature, issued_at)
  select ('00000000-0000-4000-8000-0000003673' || k)::uuid, ws,
         case when k = 'f3' then '00000000-0000-4000-8000-0000003673c3'::uuid
              else '00000000-0000-4000-8000-0000003673c2'::uuid end,
         '00000000-0000-4000-8000-0000003673c1', 'RM-' || k, 'T', '[]'::jsonb, 12000, 'EUR', 'A', 'Remind',
         'Owner', 'sig', now() - interval '40 days'
    from unnest(array['f1', 'f2', 'f3', 'f4', 'f5', 'f6', 'f7']) k;
end;
$seed$;

create or replace function pg_temp.j(p text) returns jsonb language plpgsql as $f$
begin
  return p::jsonb;
exception when others then
  return jsonb_build_object('state', p, 'level', p, 'reason', p, 'recipient', p, 'available', false, 'error', p);
end
$f$;
create or replace function pg_temp.as_user(p_user text, p_sql text, p_delegated boolean default false)
returns text language plpgsql as $f$
declare v text;
begin
  perform set_config('request.jwt.claims', (case when p_delegated
    then json_build_object('sub', '00000000-0000-4000-8000-0000003673' || p_user, 'role', 'authenticated',
                           'client_id', 'delegated')
    else json_build_object('sub', '00000000-0000-4000-8000-0000003673' || p_user, 'role', 'authenticated') end)::text, true);
  set local role authenticated;
  execute p_sql into v;
  reset role;
  return coalesce(v, 'null');
exception when others then
  reset role;
  return 'ERROR: ' || sqlerrm;
end
$f$;
create or replace function pg_temp.begin_(p_user text, p_invoice text, p_level int, p_attempt text,
                                          p_delegated boolean default false) returns text language sql as $f$
  select pg_temp.as_user(p_user, format(
    'select public.begin_reminder_email_v1(''00000000-0000-4000-8000-0000003673b1'', %L, %s, ''fr'', %L)::text',
    '00000000-0000-4000-8000-0000003673' || p_invoice, p_level, '00000000-0000-4000-8000-0000003673e' || p_attempt),
    p_delegated)
$f$;
create or replace function pg_temp.target(p_invoice text) returns jsonb language sql as $f$
  select pg_temp.j(pg_temp.as_user('a1', format(
    'select public.reminder_email_target_v1(''00000000-0000-4000-8000-0000003673b1'', %L)::text',
    '00000000-0000-4000-8000-0000003673' || p_invoice)))
$f$;
create or replace function pg_temp.sent(p_invoice text) returns int language sql as $f$
  select count(*)::int from public.invoice_reminders
   where invoice_id = ('00000000-0000-4000-8000-0000003673' || p_invoice)::uuid
$f$;
create or replace function pg_temp.finish(p_attempt text, p_outcome text, p_provider text, p_reason text)
returns text language plpgsql as $f$
begin
  return public.finish_reminder_email(('00000000-0000-4000-8000-0000003673e' || p_attempt)::uuid,
                                      p_outcome, p_provider, p_reason)::text;
exception when others then
  return 'ERROR: ' || sqlerrm;
end
$f$;

-- ── who may open an attempt ─────────────────────────────────────────
select is(pg_temp.begin_('a1', 'f1', 1, '1'), 'ERROR: reminders by e-mail are off in this space',
          'with the feature off, nothing is e-mailed');
update public.workspaces set feature_flags = feature_flags || '{"reminderEmail": true}'
 where id = '00000000-0000-4000-8000-0000003673b1';
select is(pg_temp.target('f1') ->> 'reason', 'sender_not_configured',
          'without a configured sender the channel is not offered, and the answer says why');
insert into public.purchase_order_mail_settings (workspace_id, sender_email, sender_name, has_api_key)
values ('00000000-0000-4000-8000-0000003673b1', 'billing@remind.test', 'Remind', true);
select ok((pg_temp.target('f1') ->> 'available')::boolean and pg_temp.target('f1') ->> 'recipient' = 'a2@remind.test',
          'with it, the channel is offered and names the customer''s address');
select ok(not (pg_temp.target('f3') ->> 'available')::boolean and pg_temp.target('f3') ->> 'reason' = 'no_address',
          'a customer without an address on file is not offered the channel, and the answer says why');
select is(pg_temp.begin_('a2', 'f1', 1, '1'), 'ERROR: not allowed', 'a member who issues no invoices cannot send');
select is(pg_temp.begin_('a1', 'f1', 1, '1', true), 'ERROR: not allowed', 'an assistant''s delegated session cannot send');
select is(pg_temp.begin_('a1', 'f3', 1, '1'), 'ERROR: the customer has no e-mail address on file',
          'a customer without an address is refused by the server too');
select is(pg_temp.begin_('a1', 'f1', 2, '1'), 'ERROR: the reminder level changed',
          'a level the rules do not give now is refused');

-- ── once: the attempt, its replay, the fence ─────────────────────────
select is(pg_temp.j((pg_temp.begin_('a1', 'f1', 1, '1'))) ->> 'state', 'pending', 'the issuer opens the attempt');
select ok(pg_temp.j(pg_temp.begin_('a1', 'f1', 1, '1')) ->> 'state' = 'pending'
          and pg_temp.j(pg_temp.begin_('a1', 'f1', 1, '1')) ->> 'opened' = 'false'
          and pg_temp.j(pg_temp.begin_('a1', 'f1', 1, '1')) ->> 'sendable' = 'true',
          'the same attempt id replays it, and says a young replay may still be sent');
select is(pg_temp.begin_('a2', 'f1', 1, '1'), 'ERROR: not allowed',
          'a member who issues no invoices learns nothing from a known attempt id');
select is((select count(*)::int from public.reminder_email_sends
            where invoice_id = '00000000-0000-4000-8000-0000003673f1'), 1, 'without a second attempt');
select is(pg_temp.begin_('a1', 'f1', 1, '2'),
          'ERROR: an earlier e-mail of this reminder has no confirmed outcome: check before sending again',
          'a second attempt while the first has no outcome is refused');
select is(pg_temp.as_user('a1', $q$select public.finish_reminder_email('00000000-0000-4000-8000-0000003673e1', 'accepted', 'x', '')::text$q$),
          'ERROR: permission denied for function finish_reminder_email', 'only the service role records an answer');

-- ── accepted: the reminder counts, with its e-mail evidence ─────────
select is(pg_temp.j(pg_temp.finish('1', 'accepted', 'prov-1', '')) ->> 'state', 'accepted', 'the provider''s acceptance is recorded');
select ok(pg_temp.sent('f1') = 1
          and (select ri.status = 'provider_accepted' and a.outcome = 'provider_accepted'
                      and a.detail like '%a2@remind.test%' and a.detail like '%prov-1%'
                 from public.reminder_email_sends s join public.reminder_intents ri on ri.id = s.intent_id
                 join public.reminder_attempts a on a.intent_id = ri.id and a.channel = 'email'
                where s.id = '00000000-0000-4000-8000-0000003673e1'),
          'the reminder is counted once, and its evidence says to whom, with which provider id and outcome');
select ok(pg_temp.j(pg_temp.finish('1', 'accepted', 'prov-1', '')) ->> 'state' = 'accepted' and pg_temp.sent('f1') = 1,
          'a repeated answer is a replay: no second reminder');
select is(pg_temp.finish('1', 'refused', '', 'late'), 'ERROR: this attempt already has its outcome',
          'a different answer after the first is refused');
select throws_ok($$insert into public.reminder_email_sends (id, workspace_id, invoice_id, intent_id, level, state, recipient, language, actor_member_id)
                   select gen_random_uuid(), workspace_id, invoice_id, intent_id, level, 'accepted', recipient, language, actor_member_id
                     from public.reminder_email_sends where id = '00000000-0000-4000-8000-0000003673e1'$$,
                 '23505', null, 'a second e-mail of the same invoice and level cannot exist');

-- ── refused: nothing counted, the level can be e-mailed again ───────
-- (each call is its own statement: an uncorrelated subquery would run first)
do $s$ begin
  perform set_config('t.b3', pg_temp.j(pg_temp.begin_('a1', 'f2', 1, '3')) ->> 'state', false);
  perform set_config('t.f3', pg_temp.j(pg_temp.finish('3', 'refused', '', 'invalid_from')) ->> 'state', false);
end $s$;
select ok(current_setting('t.b3') = 'pending' and current_setting('t.f3') = 'refused'
          and pg_temp.sent('f2') = 0
          and (select ri.status = 'failed' and a.outcome = 'failed' and a.detail like '%invalid_from%'
                 from public.reminder_email_sends s join public.reminder_intents ri on ri.id = s.intent_id
                 join public.reminder_attempts a on a.intent_id = ri.id and a.channel = 'email'
                where s.id = '00000000-0000-4000-8000-0000003673e3'),
          'a refusal counts no reminder and is kept as a failed attempt with its reason');
select is(pg_temp.j(pg_temp.begin_('a1', 'f2', 1, '4')) ->> 'level', '1', 'after a refusal the same level can be e-mailed again');
alter table public.reminder_email_sends disable trigger zz_system_columns_stamp;
update public.reminder_email_sends set created_datetime = now() - interval '20 minutes'
 where id = '00000000-0000-4000-8000-0000003673e4';
alter table public.reminder_email_sends enable trigger zz_system_columns_stamp;
select is(pg_temp.j(pg_temp.begin_('a1', 'f2', 1, '4')) ->> 'sendable', 'false',
          'an old pending attempt is never sent again: its replay says so');

-- ── unconfirmed: fenced until a person decides ──────────────────────
do $s$ begin
  perform set_config('t.b5', pg_temp.j(pg_temp.begin_('a1', 'f4', 1, '5')) ->> 'state', false);
  perform set_config('t.f5', pg_temp.j(pg_temp.finish('5', 'unconfirmed', '', 'no confirmed answer')) ->> 'state', false);
  perform set_config('t.b6', pg_temp.begin_('a1', 'f4', 1, '6'), false);
end $s$;
select ok(current_setting('t.b5') = 'pending' and current_setting('t.f5') = 'unconfirmed'
          and pg_temp.sent('f4') = 0
          and current_setting('t.b6') like 'ERROR: an earlier e-mail%',
          'an unconfirmed e-mail counts nothing and fences the next attempt');
do $s$ begin
  perform set_config('t.r2', pg_temp.as_user('a2', $q$select public.resolve_reminder_email_v1('00000000-0000-4000-8000-0000003673b1', '00000000-0000-4000-8000-0000003673e5', true)::text$q$), false);
  perform set_config('t.r1', pg_temp.j(pg_temp.as_user('a1', $q$select public.resolve_reminder_email_v1('00000000-0000-4000-8000-0000003673b1', '00000000-0000-4000-8000-0000003673e5', true)::text$q$)) ->> 'state', false);
end $s$;
select ok(current_setting('t.r2') = 'ERROR: not allowed' and current_setting('t.r1') = 'delivered'
          and pg_temp.sent('f4') = 1
          and exists (select 1 from public.reminder_attempts a join public.reminder_email_sends s on s.intent_id = a.intent_id
                       where s.id = '00000000-0000-4000-8000-0000003673e5' and a.channel = 'email'
                         and a.outcome = 'declared_delivered'),
          'only an issuer decides it; delivered counts the reminder as a person''s declaration');

-- ── one level served is one reminder ────────────────────────────────
do $s$ begin
  perform pg_temp.begin_('a1', 'f5', 1, '7');
  perform pg_temp.finish('7', 'unconfirmed', '', 'no confirmed answer');
  perform pg_temp.as_user('a1', $q$select public.record_invoice_reminder('00000000-0000-4000-8000-0000003673f5')::text$q$);
  perform pg_temp.as_user('a1', $q$select public.resolve_reminder_email_v1('00000000-0000-4000-8000-0000003673b1', '00000000-0000-4000-8000-0000003673e7', true)::text$q$);
end $s$;
select ok(pg_temp.sent('f5') = 1
          and exists (select 1 from public.reminder_attempts a join public.reminder_email_sends s on s.intent_id = a.intent_id
                       where s.id = '00000000-0000-4000-8000-0000003673e7' and a.outcome = 'declared_delivered'),
          'a share of the level while the e-mail had no outcome: resolved delivered, still one reminder, the e-mail''s evidence kept');
do $s$ begin
  perform pg_temp.begin_('a1', 'f7', 1, '9');
  perform pg_temp.as_user('a1', $q$select public.record_invoice_reminder('00000000-0000-4000-8000-0000003673f7')::text$q$);
  perform pg_temp.finish('9', 'accepted', 'prov-9', '');
end $s$;
select is(pg_temp.sent('f7'), 1, 'a share between the attempt and its acceptance: still one reminder');
do $s$ begin
  perform pg_temp.begin_('a1', 'f6', 1, '8');
  perform pg_temp.finish('8', 'unconfirmed', '', 'no confirmed answer');
  update public.workspaces set dunning_rules = dunning_rules || '{"automatic": true}'
   where id = '00000000-0000-4000-8000-0000003673b1';
  perform pg_temp.as_user('a1', $q$select public.sweep_payment_reminders('00000000-0000-4000-8000-0000003673b1')::text$q$);
  perform set_config('t.swept', pg_temp.sent('f6')::text, false);
  perform pg_temp.as_user('a1', $q$select public.resolve_reminder_email_v1('00000000-0000-4000-8000-0000003673b1', '00000000-0000-4000-8000-0000003673e8', true)::text$q$);
end $s$;
select ok(current_setting('t.swept') = '1' and pg_temp.sent('f6') = 1,
          'the sweep served the level while the e-mail had no outcome: resolved delivered, still one reminder');

-- ── which address of the customer ───────────────────────────────────
-- c4 only a billing record, c5 an account and a billing record, c6 a billing record without an address, c7 a managed
-- identity, c8 a billing record with half an address beside a good account, c9 one with a line break; invoice 9x
-- belongs to customer cx, and 99 is of customer c9. d9 is an invoice of another business.
do $s$
declare
  ws constant uuid := '00000000-0000-4000-8000-0000003673b1';
  other constant uuid := '00000000-0000-4000-8000-0000003673b2';
  base constant text := '00000000-0000-4000-8000-0000003673';
begin
  -- the seed is nobody's session: the last caller above is no member of the other business
  perform set_config('request.jwt.claims', '', true);
  insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
  select (base || s)::uuid, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', s || '@login.test', '',
         now(), now(), now() from unnest(array['a5', 'a6', 'a8']) s;
  insert into public.profiles (id, email) select (base || s)::uuid, s || '@remind.test' from unnest(array['a5', 'a6', 'a8']) s
  on conflict (id) do update set email = excluded.email;
  insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, environment)
  values (other, 'Other', 'FR', 'EUR', 'Europe/Paris', (base || 'a1')::uuid, 'prod');
  insert into public.members (id, workspace_id, user_id, status, origin, subscription_pct, overage_policy, managed_name, joined_at)
  select (base || c.id)::uuid, c.ws, (base || c.account)::uuid, c.status, c.origin, 0, 'blocked', 'Customer ' || c.id, now()
    from (values ('c4', ws, null, 'customer', 'delegated'), ('c5', ws, 'a5', 'active', 'invited'),
                 ('c6', ws, 'a6', 'active', 'invited'), ('c7', ws, null, 'active', 'delegated'),
                 ('c8', ws, 'a8', 'active', 'invited'), ('c9', ws, null, 'customer', 'delegated'),
                 ('d4', other, 'a5', 'active', 'invited'))
         c(id, ws, account, status, origin);
  insert into public.billing_parties (member_id, workspace_id, company, email)
  select (base || b.id)::uuid, b.ws, 'Company ' || b.id, b.email
    from (values ('c4', ws, 'billing@company.test'), ('c5', ws, 'office@company.test'), ('c6', ws, ''), ('c8', ws, 'anna@'),
                 ('c9', ws, 'x@company.test' || chr(10) || 'Bcc: y@company.test'), ('d4', other, 'office@other.test'))
         b(id, ws, email);
  insert into public.managed_identities (member_id, workspace_id, identity) values
    ((base || 'c7')::uuid, ws, '{"last_name": "Managed", "email": "managed@remind.test"}');
  insert into public.invoices (id, workspace_id, member_id, issuer_member_id, number, title, lines, total_cents,
                               currency, member_name, workspace_name, issuer_name, signature, issued_at)
  select (base || i.id)::uuid, i.ws, (base || i.customer)::uuid, (base || i.issuer)::uuid, 'RM-' || i.id, 'T', '[]'::jsonb,
         12000, 'EUR', 'A', 'Remind', 'Owner', 'sig', now() - interval '40 days'
    from (values ('94', ws, 'c4', 'c1'), ('95', ws, 'c5', 'c1'), ('96', ws, 'c6', 'c1'), ('97', ws, 'c7', 'c1'),
                 ('98', ws, 'c8', 'c1'), ('99', ws, 'c9', 'c1'), ('9b', ws, 'c4', 'c1'), ('d9', other, 'd4', 'd4'))
         i(id, ws, customer, issuer);
end $s$;
-- the answers of one read, as text: may it leave, to whom, why not, and what is typed instead of an address
create or replace function pg_temp.say(s jsonb) returns text language sql as $f$
  select concat_ws('|', s ->> 'available', s ->> 'recipient', s ->> 'reason', coalesce(s ->> 'address_problem', 'no key'))
$f$;
-- the list of reminders for invoices 94 to 99 and the one of another business, by the end of their id
create or replace function pg_temp.list_() returns jsonb language sql as $f$
  select jsonb_object_agg(right(e ->> 'invoice_id', 2), e)
    from jsonb_array_elements(pg_temp.as_user('a1', $q$select public.reminder_email_targets_v1('00000000-0000-4000-8000-0000003673b1',
      array(select ('00000000-0000-4000-8000-0000003673' || k)::uuid
              from unnest(array['94', '95', '96', '97', '98', '99', 'd9', 'f3', 'f7']) k))::text$q$)::jsonb) e
$f$;
-- the address on the page of the invoice itself
create or replace function pg_temp.page(p_invoice text) returns jsonb language sql as $f$
  select pg_temp.j(pg_temp.as_user('a1', format(
    'select public.invoice_email_state_v1(''00000000-0000-4000-8000-0000003673b1'', %L)::text',
    '00000000-0000-4000-8000-0000003673' || p_invoice)))
$f$;
create or replace function pg_temp.goes(p text) returns text language sql as $f$
  select coalesce(pg_temp.j(p) ->> 'error', concat_ws(' ', pg_temp.j(p) ->> 'recipient', pg_temp.j(p) ->> 'recipient_replaced'))
$f$;
select is(pg_temp.say(pg_temp.target('94')) || ', ' || pg_temp.goes(pg_temp.begin_('a1', '94', 1, 'a')),
          'true|billing@company.test||, billing@company.test false',
          'a reminder to a customer without an account goes to the address of the billing record');
select is(pg_temp.say(pg_temp.target('f7')), 'true|a2@remind.test||', 'only an account: the address of the account');
select is(pg_temp.say(pg_temp.target('95')), 'true|office@company.test||',
          'an account and a billing record: the address entered for invoices');
select is(pg_temp.say(pg_temp.target('96')), 'true|a6@remind.test||', 'a billing record without an address: the one of the account');
select is(pg_temp.say(pg_temp.target('97')), 'true|managed@remind.test||', 'no account: the address the business keeps for the member');
select is(pg_temp.say(pg_temp.target('98')) || ', ' || pg_temp.begin_('a1', '98', 1, 'b'),
          'false||no_address|anna@, ERROR: the customer has no e-mail address on file',
          'half an address is named and nothing leaves, least of all to the account behind it');
select is(pg_temp.say(pg_temp.target('99')) || ', ' || pg_temp.begin_('a1', '99', 1, 'b'),
          'false||no_address|x@company.test' || chr(10) || 'Bcc: y@company.test, ERROR: the customer has no e-mail address on file',
          'an address with a line break is none');
select is((select string_agg(k || ' ' || pg_temp.say(pg_temp.list_() -> k), ', ' order by k)
             from unnest(array['94', '95', '96', '97', '98', '99', 'f3', 'f7']) k),
          (select string_agg(k || ' ' || pg_temp.say(pg_temp.target(k)), ', ' order by k)
             from unnest(array['94', '95', '96', '97', '98', '99', 'f3', 'f7']) k),
          'the list of reminders says of every customer what the reminder itself says');
select is((select string_agg(k || ' ' || concat_ws('|', s ->> 'recipient', s ->> 'address_problem'), ', ' order by k)
             from unnest(array['94', '95', '96', '97', '98', '99', 'f3', 'f7']) k, pg_temp.page(k) s),
          (select string_agg(k || ' ' || concat_ws('|', s ->> 'recipient', s ->> 'address_problem'), ', ' order by k)
             from unnest(array['94', '95', '96', '97', '98', '99', 'f3', 'f7']) k, pg_temp.target(k) s),
          'and the page of the invoice names the same address');
select is((pg_temp.list_() ? 'd9')::text || ', ' || (pg_temp.target('d9') ->> 'error'), 'false, ERROR: unknown invoice',
          'an invoice of another business is neither in the list nor told');
update public.workspaces set environment = 'dev' where id = '00000000-0000-4000-8000-0000003673b1';
select is(pg_temp.goes(pg_temp.begin_('a1', '9b', 1, 'c')), 'a1@remind.test true',
          'from the test side the reminder goes to whoever sends it, also for a customer without an account');

select * from finish();
rollback;
