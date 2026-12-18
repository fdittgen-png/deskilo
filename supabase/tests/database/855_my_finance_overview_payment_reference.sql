-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #5212 (9998) -- Me's overview answers the reference an invoice still to pay asks its payer to quote: the creditor
-- reference frozen at issue, or the frozen QR reference when the business receives on a QR-IBAN. A paid invoice, a
-- credit note and an invoice older than the freeze answer null; an invoice read through a billing access answers it
-- too. Rolled back.
begin;
select plan(7);

create or replace function pg_temp.seed() returns void language plpgsql as $seed$
declare
  u_o uuid := '00000000-0000-4000-8000-000005212a01';
  u_1 uuid := '00000000-0000-4000-8000-000005212a02';
  u_g uuid := '00000000-0000-4000-8000-000005212a03';
  ws uuid; m_o uuid; m_1 uuid; s1 uuid; d date;
begin
  insert into auth.users (id, instance_id, aud, role, email, encrypted_password,
                          email_confirmed_at, created_at, updated_at)
  select u, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
         'reference-' || u || '@deskilo.test', '', now(), now(), now()
    from unnest(array[u_o, u_1, u_g]) u;
  insert into public.workspaces (name, country_code, currency_code, timezone, created_by, feature_flags)
  values ('Reference', 'FR', 'EUR', 'Europe/Paris', u_o,
          '{"moneyTab": true, "invoicing": true, "standaloneInvoicing": true}'::jsonb)
  returning id into ws;
  insert into public.members (workspace_id, user_id, is_owner, is_admin, status, joined_at)
  values (ws, u_o, true, true, 'active', '2026-01-01') returning id into m_o;
  insert into public.members (workspace_id, user_id, is_owner, is_admin, status, joined_at)
  values (ws, u_1, false, false, 'active', '2026-01-01') returning id into m_1;
  insert into public.members (workspace_id, user_id, is_admin, status, origin, subscription_pct, overage_policy)
  values (ws, null, false, 'customer', 'delegated', 0, 'blocked') returning id into s1;
  d := public.workspace_today(ws);
  insert into public.invoices (workspace_id, member_id, issuer_member_id, number, title, lines,
                               total_cents, currency, member_name, workspace_name, issuer_name, signature)
  values (ws, m_1, m_o, 'INV-2026-0060', 'Open', '[]'::jsonb, 6000, 'EUR', 'One', 'Reference', 'Owner', 'sig'),
         (ws, m_1, m_o, 'INV-2026-0061', 'Paid', '[]'::jsonb, 6000, 'EUR', 'One', 'Reference', 'Owner', 'sig'),
         (ws, m_1, m_o, 'AV-2026-0001', 'Credit', '[]'::jsonb, -6000, 'EUR', 'One', 'Reference', 'Owner', 'sig');
  insert into public.invoice_matches (workspace_id, invoice_id, paid_cents, resolution, status)
  select ws, i.id, 6000, 'exact', 'confirmed' from public.invoices i where i.workspace_id = ws and i.number = 'INV-2026-0061';
  -- An invoice issued before the freeze of the creditor reference.
  alter table public.invoices disable trigger invoice_qrr_freeze;
  insert into public.invoices (workspace_id, member_id, issuer_member_id, number, title, lines,
                               total_cents, currency, member_name, workspace_name, issuer_name, signature)
  values (ws, m_1, m_o, 'INV-2025-0009', 'Old', '[]'::jsonb, 6000, 'EUR', 'One', 'Reference', 'Owner', 'sig');
  alter table public.invoices enable trigger invoice_qrr_freeze;
  -- A billing subject's standalone invoice, read by the holder of its grant.
  insert into public.invoices (workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency,
                               member_name, workspace_name, issuer_name, signature, period, issued_at, kind,
                               source, service_date, due_on)
  values (ws, s1, m_o, 'INV-2026-0070', 'Grant', '[]'::jsonb, 6000, 'EUR', 'Lindner', 'Reference', 'Owner', 'sig',
          null, d - 5, 'full', 'standalone', d - 5, d + 10);
  insert into public.billing_access_grants (workspace_id, financial_subject_id, request_id, inviter_user_id,
                                            principal_user_id, accepted_at)
  values (ws, s1, gen_random_uuid(), u_o, u_g, now());
  perform set_config('t.ws', ws::text, false);
  perform set_config('t.member', u_1::text, false);
  perform set_config('t.grant', u_g::text, false);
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
create or replace function pg_temp.ref(p_user text, p_number text) returns text language sql as $f$
  select e ->> 'payment_reference' from jsonb_array_elements(pg_temp.overview(p_user) -> 'invoices') e
   where e ->> 'number' = p_number;
$f$;
create or replace function pg_temp.snap(p_number text, p_key text) returns text language sql as $f$
  select legal_snapshot ->> p_key from public.invoices
   where workspace_id = current_setting('t.ws')::uuid and number = p_number;
$f$;

select is(pg_temp.ref('t.member', 'INV-2026-0060'), 'RF72INV20260060',
  'an open invoice of 60.00 answers its frozen creditor reference');
select ok(pg_temp.ref('t.member', 'INV-2026-0061') is null, 'a paid invoice answers none');
select ok(pg_temp.ref('t.member', 'AV-2026-0001') is null, 'a credit note answers none');
select ok(pg_temp.ref('t.member', 'INV-2025-0009') is null, 'an invoice older than the freeze answers none');
select is(pg_temp.ref('t.grant', 'INV-2026-0070'), 'RF93INV20260070',
  'an invoice read through a billing access answers it too');

-- The business receives on a QR-IBAN: the frozen QR reference is the one to quote.
set local session_replication_role = replica;
update public.workspaces set payment_instructions = coalesce(payment_instructions, '{}'::jsonb)
       || '{"qr_iban": "CH4431999123000889012"}'::jsonb
 where id = current_setting('t.ws')::uuid;
set local session_replication_role = origin;
select is(pg_temp.ref('t.member', 'INV-2026-0060'), pg_temp.snap('INV-2026-0060', 'qrr'),
  'with a QR-IBAN the frozen QR reference is answered');
select ok(pg_temp.snap('INV-2026-0060', 'qrr') ~ '^1[0-9]{26}$', 'that reference is the frozen 27-digit one');

select * from finish();
rollback;
