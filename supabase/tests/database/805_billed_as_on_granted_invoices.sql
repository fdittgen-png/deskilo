-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4950 (1214) -- Me's overview names the debtor of each invoice read through a billing access: `billed_as`, the
-- company and then the first and last name the seller keeps in `billing_parties`, as the preview of the access words it
-- (0910). Two debtors of one business read by one account are told apart by name; the account's own invoice answers
-- none; an account without the access reads neither row, and a caller who is not signed in is refused. Rolled back.
begin;
select plan(6);

create or replace function pg_temp.seed() returns void language plpgsql as $seed$
declare
  u_o uuid := '00000000-0000-4000-8000-000000004950';
  u_1 uuid := '00000000-0000-4000-8000-000000004951';
  u_g uuid := '00000000-0000-4000-8000-000000004952';
  ws uuid; m_o uuid; m_1 uuid; s1 uuid; s2 uuid; d date;
begin
  insert into auth.users (id, instance_id, aud, role, email, encrypted_password,
                          email_confirmed_at, created_at, updated_at)
  select u, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
         'billed-as-' || u || '@deskilo.test', '', now(), now(), now()
    from unnest(array[u_o, u_1, u_g]) u;
  insert into public.workspaces (name, country_code, currency_code, timezone, created_by, feature_flags)
  values ('Billed As', 'FR', 'EUR', 'Europe/Paris', u_o,
          '{"moneyTab": true, "invoicing": true, "standaloneInvoicing": true}'::jsonb)
  returning id into ws;
  insert into public.members (workspace_id, user_id, is_owner, is_admin, status, joined_at)
  values (ws, u_o, true, true, 'active', '2026-01-01') returning id into m_o;
  insert into public.members (workspace_id, user_id, is_owner, is_admin, status, joined_at)
  values (ws, u_g, false, false, 'active', '2026-01-01') returning id into m_1;
  insert into public.members (workspace_id, user_id, is_admin, status, origin, subscription_pct, overage_policy)
  values (ws, null, false, 'customer', 'delegated', 0, 'blocked') returning id into s1;
  insert into public.members (workspace_id, user_id, is_admin, status, origin, subscription_pct, overage_policy)
  values (ws, null, false, 'customer', 'delegated', 0, 'blocked') returning id into s2;
  insert into public.billing_parties (member_id, workspace_id, company, first_name, last_name)
  values (s1, ws, 'Lindner Beratung', '', ''),
         (s2, ws, '', 'Anna', 'Lindner');
  d := public.workspace_today(ws);
  insert into public.invoices (workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency,
                               member_name, workspace_name, issuer_name, signature, period, issued_at, kind,
                               source, service_date, due_on)
  values (ws, s1, m_o, 'INV-2026-4950', 'Company', '[]'::jsonb, 6000, 'EUR', 'Lindner', 'Billed As', 'Owner', 'sig',
          null, d - 5, 'full', 'standalone', d - 5, d + 10),
         (ws, s2, m_o, 'INV-2026-4951', 'Person', '[]'::jsonb, 4000, 'EUR', 'Anna', 'Billed As', 'Owner', 'sig',
          null, d - 4, 'full', 'standalone', d - 4, d + 10);
  insert into public.invoices (workspace_id, member_id, issuer_member_id, number, title, lines,
                               total_cents, currency, member_name, workspace_name, issuer_name, signature)
  values (ws, m_1, m_o, 'INV-2026-4952', 'Own', '[]'::jsonb, 5000, 'EUR', 'Grant', 'Billed As', 'Owner', 'sig');
  insert into public.billing_access_grants (workspace_id, financial_subject_id, request_id, inviter_user_id,
                                            principal_user_id, accepted_at)
  values (ws, s1, gen_random_uuid(), u_o, u_g, now()),
         (ws, s2, gen_random_uuid(), u_o, u_g, now());
  perform set_config('t.grant', u_g::text, false);
  perform set_config('t.other', u_1::text, false);
end
$seed$;
do $$ begin perform pg_temp.seed(); end $$;

create or replace function pg_temp.overview(p_user text) returns jsonb language plpgsql as $f$
declare v jsonb;
begin
  perform set_config('request.jwt.claims',
    json_build_object('sub', current_setting(p_user), 'role', 'authenticated')::text, true);
  set local role authenticated;
  v := public.my_finance_overview_v2();
  reset role;
  return v;
end
$f$;
grant execute on all functions in schema pg_temp to authenticated;
create or replace function pg_temp.row_of(p_user text, p_number text) returns jsonb language sql as $f$
  select e from jsonb_array_elements(pg_temp.overview(p_user) -> 'invoices') e where e ->> 'number' = p_number;
$f$;

select is(pg_temp.row_of('t.grant', 'INV-2026-4950') ->> 'billed_as', 'Lindner Beratung',
  'an invoice read through a grant names its debtor company');
select is(pg_temp.row_of('t.grant', 'INV-2026-4951') ->> 'billed_as', 'Anna Lindner',
  'a debtor without a company is named by first and last name');
select is(pg_temp.row_of('t.grant', 'INV-2026-4951') ->> 'access', 'billing_grant',
  'that row is read through the grant');
select ok(pg_temp.row_of('t.grant', 'INV-2026-4952') ->> 'billed_as' is null,
  'the account''s own invoice names no debtor');
select ok(pg_temp.row_of('t.other', 'INV-2026-4950') is null,
  'an account without the access reads no debtor''s invoice');

-- Refusal: a caller who is not signed in reads nothing.
do $$ begin
  perform set_config('request.jwt.claims', '{"role": "authenticated"}', true);
end $$;
set local role authenticated;
select throws_ok('select public.my_finance_overview_v2()', 'P0001', 'not authenticated',
  'a caller who is not signed in is refused');
reset role;

select * from finish();
rollback;
