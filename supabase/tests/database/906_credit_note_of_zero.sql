-- SPDX-License-Identifier: AGPL-3.0-or-later
-- A person's own finances tell a credit note of zero from an invoice of zero: the overview and the invoices of the activity
-- answer for every document whether it credits an invoice, also for a document read through an access to the invoices.
-- A payment and a usage answer null, amounts and order stay as they were, and a caller who is not signed in is refused.
-- Rolled back.
begin;
select plan(13);

-- A business with a member who has five documents, a payment and a usage, and a customer whose invoices that member reads
-- through an access.
create or replace function pg_temp.seed() returns void language plpgsql as $seed$
declare
  u_o uuid := '00000000-0000-4000-8000-000000009060';
  u_m uuid := '00000000-0000-4000-8000-000000009061';
  ws uuid; m_o uuid; m_1 uuid; s1 uuid; v_plain uuid; v_held uuid;
begin
  insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
  select u, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
         'credit-of-zero-' || u || '@deskilo.test', '', now(), now(), now()
    from unnest(array[u_o, u_m]) u;
  insert into public.workspaces (name, country_code, currency_code, timezone, created_by, feature_flags)
  values ('Credit of zero', 'FR', 'EUR', 'Europe/Paris', u_o,
          '{"moneyTab": true, "invoicing": true, "standaloneInvoicing": true}'::jsonb)
  returning id into ws;
  insert into public.members (workspace_id, user_id, is_owner, is_admin, status, joined_at)
  values (ws, u_o, true, true, 'active', '2026-01-01') returning id into m_o;
  insert into public.members (workspace_id, user_id, is_owner, is_admin, status, joined_at)
  values (ws, u_m, false, false, 'active', '2026-01-01') returning id into m_1;
  insert into public.members (workspace_id, user_id, is_admin, status, origin, subscription_pct, overage_policy)
  values (ws, null, false, 'customer', 'delegated', 0, 'blocked') returning id into s1;
  insert into public.invoices (workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency,
                               member_name, workspace_name, issuer_name, signature, issued_at)
  values (ws, m_1, m_o, 'ORDINARY', 'Goods', '[]'::jsonb, 5000, 'EUR', 'Mia', 'Credit of zero', 'Owner', 'sig', now() - interval '5 days')
  returning id into v_plain;
  insert into public.invoices (workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency,
                               member_name, workspace_name, issuer_name, signature, issued_at)
  values (ws, s1, m_o, 'HELD', 'Goods', '[]'::jsonb, 6000, 'EUR', 'Lindner', 'Credit of zero', 'Owner', 'sig', now() - interval '5 days')
  returning id into v_held;
  insert into public.invoices (workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency,
                               member_name, workspace_name, issuer_name, signature, issued_at, credit_of_invoice_id)
  values (ws, m_1, m_o, 'NOTHING-TO-PAY', 'Free', '[]'::jsonb, 0, 'EUR', 'Mia', 'Credit of zero', 'Owner', 'sig', now() - interval '4 days', null),
         (ws, m_1, m_o, 'CREDIT-BELOW', 'Goods', '[]'::jsonb, -2000, 'EUR', 'Mia', 'Credit of zero', 'Owner', 'sig', now() - interval '3 days', v_plain),
         (ws, m_1, m_o, 'CREDIT-ZERO', 'Goods', '[]'::jsonb, 0, 'EUR', 'Mia', 'Credit of zero', 'Owner', 'sig', now() - interval '2 days', v_plain),
         (ws, m_1, m_o, 'MONTH-BELOW', 'Month', '[]'::jsonb, -700, 'EUR', 'Mia', 'Credit of zero', 'Owner', 'sig', now() - interval '1 day', null),
         (ws, s1, m_o, 'HELD-CREDIT-ZERO', 'Goods', '[]'::jsonb, 0, 'EUR', 'Lindner', 'Credit of zero', 'Owner', 'sig', now() - interval '2 days', v_held);
  insert into public.billing_access_grants (workspace_id, financial_subject_id, request_id, inviter_user_id,
                                            principal_user_id, accepted_at)
  values (ws, s1, gen_random_uuid(), u_o, u_m, now());
  insert into public.ledger_entries (workspace_id, member_id, kind, category, amount_cents, description, period)
  values (ws, m_1, 'credit', 'payment', 5000, 'bank transfer', '2026-09');
  insert into public.payment_intents (workspace_id, member_id, provider, order_id, amount_cents, currency, period, reference, status)
  values (ws, m_1, 'stripe', 'credit-of-zero', 1200, 'EUR', '2026-09', 'try', 'failed');
  insert into public.usage_records (workspace_id, member_id, period, reserved_from, reserved_to, counted_minutes, reserved_minutes, space_label)
  values (ws, m_1, '2026-09', now() - interval '3 hours', now() - interval '1 hour', 120, 120, 'A1');
  perform set_config('t.member', u_m::text, false);
end
$seed$;
do $$ begin perform pg_temp.seed(); end $$;

-- What the member's app gets from the read [p_call].
create or replace function pg_temp.answer(p_call text) returns jsonb language plpgsql as $f$
declare v jsonb;
begin
  perform set_config('request.jwt.claims',
    json_build_object('sub', current_setting('t.member'), 'role', 'authenticated')::text, true);
  set local role authenticated;
  execute p_call into v;
  reset role;
  return v;
end
$f$;
create or replace function pg_temp.overview() returns jsonb language sql as $f$
  select pg_temp.answer('select public.my_finance_overview_v2()') -> 'invoices';
$f$;
create or replace function pg_temp.activity(p_kind text) returns jsonb language sql as $f$
  select pg_temp.answer(format('select public.my_financial_activity_v2(%L)', p_kind));
$f$;
-- Of the documents [p_rows], which credit an invoice: "number=answer", by number.
create or replace function pg_temp.told(p_rows jsonb, p_name text) returns text language sql as $f$
  select string_agg((e ->> p_name) || '=' || coalesce(e ->> 'credits_invoice', '?'), ' ' order by e ->> p_name collate "C")
    from jsonb_array_elements(p_rows) e;
$f$;

select is(pg_temp.told(pg_temp.overview(), 'number'),
  'CREDIT-BELOW=true CREDIT-ZERO=true HELD=false HELD-CREDIT-ZERO=true MONTH-BELOW=false NOTHING-TO-PAY=false ORDINARY=false',
  'the overview says of every document whether it credits an invoice');
select is(pg_temp.told(pg_temp.activity('invoices'), 'reference'),
  'CREDIT-BELOW=true CREDIT-ZERO=true HELD=false HELD-CREDIT-ZERO=true MONTH-BELOW=false NOTHING-TO-PAY=false ORDINARY=false',
  'the activity says the same of the same documents');
select is((select e ->> 'access' from jsonb_array_elements(pg_temp.overview()) e where e ->> 'number' = 'HELD-CREDIT-ZERO'),
  'billing_grant', 'one of them is read through an access to the invoices');
select ok(not exists (select 1 from jsonb_array_elements(pg_temp.overview() || pg_temp.activity('invoices')) e
                       where e ? 'credit_of_invoice_id'),
  'which invoice is credited is not answered');

select is(jsonb_array_length(pg_temp.activity('payments')), 2, 'a payment received and one that failed are listed');
select ok((select bool_and(e ? 'credits_invoice' and e -> 'credits_invoice' = 'null'::jsonb)
             from jsonb_array_elements(pg_temp.activity('payments')) e), 'and neither says that it credits an invoice');
select is(jsonb_array_length(pg_temp.activity('usage')), 1, 'the usage is listed');
select ok((select bool_and(e ? 'credits_invoice' and e -> 'credits_invoice' = 'null'::jsonb)
             from jsonb_array_elements(pg_temp.activity('usage')) e), 'and does not say so either');

select is((select string_agg((e ->> 'number') || ' ' || (e ->> 'total_cents') || ' ' || (e ->> 'still_due_cents') || ' ' || (e ->> 'payable'), ', ' order by n)
             from jsonb_array_elements(pg_temp.overview()) with ordinality x(e, n) where e ->> 'access' = 'member'),
  'MONTH-BELOW -700 0 false, CREDIT-ZERO 0 0 false, CREDIT-BELOW -2000 0 false, NOTHING-TO-PAY 0 0 false, ORDINARY 5000 3000 true',
  'the amounts and the order are what they were, what was credited is off the invoice, and no credit note can be paid');
select is((select string_agg(e ->> 'amount_cents', ' ' order by n)
             from jsonb_array_elements(pg_temp.activity('invoices')) with ordinality x(e, n)
            where e ->> 'reference' not like 'HELD%'),
  '-700 0 -2000 0 5000', 'the activity keeps its amounts, the newest first');
select is((select pg_temp.told(pg_temp.answer(format('select public.my_financial_activity_v2(''invoices'', %L, %L)', e ->> 'occurred_at', e ->> 'id')), 'reference')
             from jsonb_array_elements(pg_temp.activity('invoices')) e where e ->> 'reference' = 'CREDIT-BELOW'),
  'HELD=false NOTHING-TO-PAY=false ORDINARY=false', 'the page after a document goes on with the older ones');

-- Refusal: a caller who is not signed in reads nothing.
do $$ begin
  perform set_config('request.jwt.claims', '{"role": "authenticated"}', true);
end $$;
set local role authenticated;
select throws_ok('select public.my_finance_overview_v2()', 'P0001', 'not authenticated',
  'a caller who is not signed in is refused the overview');
select throws_ok($q$select public.my_financial_activity_v2('invoices')$q$, 'P0001', 'not authenticated',
  'and the activity');
reset role;

select * from finish();
rollback;
