-- SPDX-License-Identifier: AGPL-3.0-or-later
--
-- From 1 January 2027 two notes on Italian documents name the law in force. The day of a document decides, and a credit
-- note freezes the day of the invoice it credits, so it names no law that invoice did not name.
begin;
select plan(11);

create or replace function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select format('00000000-0000-4000-8000-0000569600%s', lpad(n::text, 2, '0'))::uuid
$f$;
-- the words of the Italian note p_key on p_on, and whether they wait for a confirmation
create or replace function pg_temp.note(p_key text, p_on date) returns text language sql stable as $f$
  select string_agg((t.value ->> 'text') || case when t.confirmed then ' (confirmed)' else '' end, ' | ')
    from public.tax_reference t
   where t.domain = 'exemption_text' and t.country = 'IT' and t.key = p_key
     and t.valid_from <= p_on and (t.valid_to is null or t.valid_to > p_on)
$f$;
-- an invoice of p_at as the app issues it, the server freezes its legal snapshot; p_credits is the number it gives back
create or replace function pg_temp.invoice(p_ws int, p_number text, p_at timestamptz, p_credits text default null)
returns void language sql as $f$
  insert into public.invoices (workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency, member_name,
                               workspace_name, issuer_name, signature, kind, issued_at, credit_of_invoice_id)
  select pg_temp.u(p_ws), pg_temp.u(p_ws + 1), pg_temp.u(p_ws + 1), p_number, p_number,
         jsonb_build_array(jsonb_build_object('kind', 'service', 'label', 'Quota', 'quantity', 1, 'amount_cents', x.cents, 'vat_percent', 0)),
         x.cents, 'EUR', 'M', 'W', 'M', 's', 'full', p_at, (select i.id from public.invoices i where i.number = p_credits)
    from (select case when p_credits is null then 10000 else -10000 end as cents) x
$f$;
create or replace function pg_temp.notes_on(p_number text) returns text language sql stable as $f$
  select coalesce(legal_snapshot ->> 'notes_on', '-') from public.invoices where number = p_number
$f$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values (pg_temp.u(1), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'italian-notes@deskilo.test', '', now(), now(), now());
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, vat_regime, feature_flags)
values (pg_temp.u(10), 'Studio', 'IT', 'EUR', 'Europe/Rome', pg_temp.u(1), 'exempt', '{"moneyTab": true, "invoicing": true}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status)
values (pg_temp.u(11), pg_temp.u(10), pg_temp.u(1), true, true, 'active');
select pg_temp.invoice(10, 'DEC', '2026-12-31 18:00+01');
select pg_temp.invoice(10, 'NIGHT', '2027-01-01 00:30+01');
select pg_temp.invoice(10, 'DEC-CN', '2027-01-08 10:00+01', 'DEC');
select pg_temp.invoice(10, 'NIGHT-CN', '2027-01-08 10:00+01', 'NIGHT');

-- ── the notes by the day ──
select is(pg_temp.note('exempt', '2026-12-31'), 'Operazione senza applicazione dell''IVA ai sensi dell''art. 1, commi 54-89, L. 190/2014.',
          'the flat rate until 31 December');
select is(pg_temp.note('exempt', '2027-01-01'), 'Operazione senza applicazione dell''IVA ai sensi degli artt. 232-243, D.Lgs. 117/2026.',
          'the flat rate from 1 January');
select is(pg_temp.note('exigibility_receipts', '2026-12-31'), 'IVA per cassa (art. 32-bis D.L. 83/2012).', 'VAT due when paid until 31 December');
select is(pg_temp.note('exigibility_receipts', '2027-01-01'), 'IVA per cassa (art. 132 D.Lgs. 10/2026).', 'VAT due when paid from 1 January');
select is((select count(*)::int from public.tax_reference where domain = 'exemption_text' and country = 'IT' and valid_from = '2027-01-01'
             and source like '%version 1.5 of 20 November 2026%fatturapa.gov.it%' and not confirmed), 2, 'both name their source and wait for a confirmation');
select is((select count(*)::int from public.tax_reference where domain = 'exemption_text' and country <> 'IT' and valid_to = '2027-01-01'), 0,
          'no note of another country ends that day');

-- ── what a document freezes ──
select is(pg_temp.notes_on('DEC') || pg_temp.notes_on('NIGHT'), '--', 'an invoice has its own day and freezes no other');
select is(pg_temp.notes_on('DEC-CN'), '2026-12-31', 'a credit note of January freezes the day of its invoice of December');
select is(pg_temp.notes_on('NIGHT-CN'), '2027-01-01', 'the day is the one of the business, not of UTC');
select is((select count(*)::int from public.invoices i where i.workspace_id = pg_temp.u(10) and i.legal_snapshot ->> 'fingerprint' is distinct from
             encode(extensions.digest(convert_to((i.legal_snapshot - 'fingerprint')::text, 'UTF8'), 'sha256'), 'hex')), 0, 'the fingerprint covers the key');
select ok(not has_function_privilege('authenticated', 'public.invoice_legal_snapshot_credited(public.invoices)', 'execute')
          and not has_function_privilege('anon', 'public.invoice_legal_snapshot_credited(public.invoices)', 'execute'), 'the function stays closed to people');
select * from finish();
rollback;
