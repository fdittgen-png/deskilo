-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4165 (1042) -- an account holding a live billing-access grant (0910) of a billing subject pays and declares the payments
-- of that subject's standalone invoices, and continues its online payment, without being a member. Another subject, an
-- account with no grant, and a revoked grant are refused (DKC02, DKC10); a declaration's actor is the subject and its
-- payload names the grant; the input refusals carry their codes (DKC07, DKC15, DKC17). After a revocation the payment
-- stays the subject's. Rolled back.
begin;
select plan(19);

create or replace function pg_temp.seed() returns void language plpgsql as $seed$
declare
  u_o uuid := '00000000-0000-4000-8000-0000041650c1';
  u_g uuid := '00000000-0000-4000-8000-0000041650c2';
  u_x uuid := '00000000-0000-4000-8000-0000041650c3';
  ws uuid; m_o uuid; s1 uuid; s2 uuid; d date; g uuid;
begin
  insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
  select u, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
         'grant-pays-' || u || '@deskilo.test', '', now(), now(), now()
    from unnest(array[u_o, u_g, u_x]) u;
  insert into public.workspaces (name, country_code, currency_code, timezone, created_by, feature_flags)
  values ('Grant pays', 'FR', 'EUR', 'Europe/Paris', u_o,
          '{"moneyTab": true, "invoicing": true, "onlinePayments": true, "standaloneInvoicing": true}'::jsonb)
  returning id into ws;
  delete from public.validation_policies where workspace_id = ws;
  insert into public.members (workspace_id, user_id, is_owner, is_admin, status, joined_at)
  values (ws, u_o, true, true, 'active', '2026-01-01') returning id into m_o;
  insert into public.members (workspace_id, user_id, is_admin, status, origin, subscription_pct, overage_policy)
  values (ws, null, false, 'customer', 'delegated', 0, 'blocked') returning id into s1;
  insert into public.members (workspace_id, user_id, is_admin, status, origin, subscription_pct, overage_policy)
  values (ws, null, false, 'customer', 'delegated', 0, 'blocked') returning id into s2;
  d := public.workspace_today(ws);
  insert into public.invoices (workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency,
                               member_name, workspace_name, issuer_name, signature, period, issued_at, kind,
                               source, service_date, due_on)
  values (ws, s1, m_o, 'GP-1', 'G1', '[]'::jsonb, 1000, 'EUR', 'Lindner', 'Grant pays', 'Owner', 'sig', null, d - 5, 'full', 'standalone', d - 5, d + 10),
         (ws, s1, m_o, 'GP-2', 'G2', '[]'::jsonb, 500, 'EUR', 'Lindner', 'Grant pays', 'Owner', 'sig', null, d - 5, 'full', 'standalone', d - 5, d + 10),
         (ws, s2, m_o, 'GP-3', 'G3', '[]'::jsonb, 700, 'EUR', 'Other', 'Grant pays', 'Owner', 'sig', null, d - 5, 'full', 'standalone', d - 5, d + 10);
  insert into public.billing_access_grants (workspace_id, financial_subject_id, request_id, inviter_user_id, principal_user_id, accepted_at)
  values (ws, s1, gen_random_uuid(), u_o, u_g, now()) returning id into g;
  perform set_config('t.ws', ws::text, true);
  perform set_config('t.s1', s1::text, true);
  perform set_config('t.s2', s2::text, true);
  perform set_config('t.grant', g::text, true);
  perform set_config('t.today', d::text, true);
  perform set_config('t.req_open', gen_random_uuid()::text, true);
  perform set_config('t.req_decl', gen_random_uuid()::text, true);
end;
$seed$;
select pg_temp.seed();

create or replace function pg_temp.inv(p_number text) returns uuid language sql as
  $$ select id from public.invoices where number = p_number $$;
create or replace function pg_temp.act(p_user text) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims',
    json_build_object('sub', '00000000-0000-4000-8000-0000041650' || p_user, 'role', 'authenticated')::text, true);
end $$;
create or replace function pg_temp.open_sp(p_number text, p_amount int, p_request uuid, p_subject text)
returns uuid language sql as $$
  select id from public.open_standalone_payment_intent_v1(current_setting('t.ws')::uuid,
    current_setting(p_subject)::uuid, 'stripe', p_amount, 'EUR', p_request, array[pg_temp.inv(p_number)])
$$;
create or replace function pg_temp.declare_sp(p_number text, p_amount int, p_request uuid, p_subject text default 't.s1')
returns uuid language sql as $$
  select public.record_standalone_payment_v1(current_setting('t.ws')::uuid, current_setting(p_subject)::uuid,
    p_amount, 'transfer', 'bank_transfer', current_setting('t.today')::date, array[pg_temp.inv(p_number)], p_request)
$$;
create or replace function pg_temp.code(p_sql text) returns text language plpgsql as $$
begin execute p_sql; return null; exception when others then return sqlstate; end $$;
grant execute on all functions in schema pg_temp to authenticated;

-- ── the grant holder pays online ─────────────────────────────────────────
select pg_temp.act('c2');
set local role authenticated;
select ok(pg_temp.open_sp('GP-1', 1000, current_setting('t.req_open')::uuid, 't.s1') is not null,
  'the grant holder opens an online payment of their subject''s invoice');
reset role;
select set_config('t.intent', (select id::text from public.payment_intents where request_id = current_setting('t.req_open')::uuid), true);
select is((select member_id::text from public.payment_intents where id = current_setting('t.intent')::uuid), current_setting('t.s1'),
  'the payment is the subject''s, not the account''s');
set local role authenticated;
select is(pg_temp.code($$select pg_temp.open_sp('GP-3', 700, gen_random_uuid(), 't.s2')$$), 'DKC02',
  'another subject of the same business is not the grant holder''s to pay');
select is(pg_temp.code($$select public.open_standalone_payment_intent_v1(current_setting('t.ws')::uuid,
    null, 'stripe', 700, 'USD', gen_random_uuid(), array[]::uuid[])$$), 'DKC02',
  'a payment that names no subject is nobody''s own: refused before its currency is judged');
select is(pg_temp.code($$select public.open_standalone_payment_intent_v1(current_setting('t.ws')::uuid,
    current_setting('t.s1')::uuid, 'stripe', 700, 'EUR', gen_random_uuid(), array[pg_temp.inv('GP-3')])$$), 'DKC01',
  'nor is another subject''s invoice, named under the grant holder''s own subject: none of the subject''s is named');
select is((public.resume_payment_claim(current_setting('t.ws')::uuid, current_setting('t.intent')::uuid) ->> 'id'),
  current_setting('t.intent'), 'the grant holder continues the payment it opened');
select ok(jsonb_path_exists(public.my_finance_overview_v2(), '$.** ? (@.claim_can_continue == true)'),
  'the overview offers the grant holder to continue it');

-- ── the grant holder declares a payment ──────────────────────────────────
select ok(pg_temp.declare_sp('GP-2', 500, current_setting('t.req_decl')::uuid) is not null,
  'the grant holder declares a payment of their subject''s invoice');
reset role;
select set_config('t.event', (select id::text from public.events where payload ->> 'request_id' = current_setting('t.req_decl')), true);
select is((select actor_member_id::text from public.events where id = current_setting('t.event')::uuid), current_setting('t.s1'),
  'the declaration''s actor is the subject itself');
select is((select payload ->> 'billing_grant_id' from public.events where id = current_setting('t.event')::uuid), current_setting('t.grant'),
  'and it names the grant that declared it');
select pg_temp.act('c2');
set local role authenticated;
select is(pg_temp.declare_sp('GP-2', 500, current_setting('t.req_decl')::uuid)::text, current_setting('t.event'),
  'the same request replays the same declaration');
select is(pg_temp.code(format($$select pg_temp.declare_sp('GP-2', 400, %L::uuid)$$, current_setting('t.req_decl'))), 'DKC15',
  'the same request with another amount is refused');
select is(pg_temp.code($$select pg_temp.declare_sp('GP-2', 0, gen_random_uuid())$$), 'DKC07', 'an amount that is not positive');
select is(pg_temp.code($$select pg_temp.declare_sp('GP-2', 500, null)$$), 'DKC17', 'a declaration names its request id');
select is(pg_temp.code($$select pg_temp.declare_sp('GP-3', 700, gen_random_uuid(), 't.s2')$$), 'DKC02',
  'another subject is not the grant holder''s to declare');

-- ── an account with no grant ─────────────────────────────────────────────
select pg_temp.act('c3');
select is(pg_temp.code($$select pg_temp.open_sp('GP-1', 1000, gen_random_uuid(), 't.s1')$$), 'DKC02',
  'an account with no grant does not pay the subject''s invoice');

-- ── the grant is revoked ─────────────────────────────────────────────────
reset role;
update public.billing_access_grants set revoked_at = now(), revoked_by_user_id = '00000000-0000-4000-8000-0000041650c1'
 where id = current_setting('t.grant')::uuid;
select pg_temp.act('c2');
set local role authenticated;
select is(pg_temp.code(format($$select public.resume_payment_claim(%L::uuid, %L::uuid)$$, current_setting('t.ws'), current_setting('t.intent'))),
  'DKC10', 'after a revocation the account no longer continues the payment');
reset role;
select is((select member_id::text from public.payment_intents where id = current_setting('t.intent')::uuid), current_setting('t.s1'),
  'and the payment stays the subject''s');
select is(has_function_privilege('authenticated', 'public.billing_grant_live(uuid,uuid)', 'execute'), false,
  'the grant check is internal');

select * from finish();
rollback;