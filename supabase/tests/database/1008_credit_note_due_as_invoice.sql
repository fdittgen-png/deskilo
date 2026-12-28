-- SPDX-License-Identifier: AGPL-3.0-or-later
--
-- A credit note says when VAT is due as its invoice did, although the business has chosen another rule since. The printed
-- sentence, the electronic invoice and the return read it from what the document froze.
begin;
select plan(7);

create or replace function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select format('00000000-0000-4000-8000-0000569601%s', lpad(n::text, 2, '0'))::uuid
$f$;
-- a document as the app issues it, the server freezes its legal snapshot; p_credits is the number it gives back
create or replace function pg_temp.invoice(p_number text, p_credits text default null) returns void language sql as $f$
  insert into public.invoices (workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency, member_name,
                               workspace_name, issuer_name, signature, kind, issued_at, credit_of_invoice_id)
  select pg_temp.u(10), pg_temp.u(11), pg_temp.u(11), p_number, p_number,
         jsonb_build_array(jsonb_build_object('kind', 'service', 'label', 'Quota', 'quantity', 1, 'amount_cents', x.cents, 'vat_percent', 22)),
         x.cents, 'EUR', 'M', 'W', 'M', 's', 'full', now(), (select i.id from public.invoices i where i.number = p_credits)
    from (select case when p_credits is null then 12200 else -12200 end as cents) x
$f$;
create or replace function pg_temp.due(p_number text) returns text language sql stable as $f$
  select coalesce(legal_snapshot ->> 'vat_exigibility', '-') from public.invoices where number = p_number
$f$;
-- what the business chooses today
create or replace function pg_temp.choose(p_option text, p_due text) returns void language sql as $f$
  update public.workspaces set invoice_legal = jsonb_build_object('vat_tax_point', p_option, 'vat_exigibility', p_due) where id = pg_temp.u(10)
$f$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values (pg_temp.u(1), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'due-as-invoice@deskilo.test', '', now(), now(), now());
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, vat_regime, feature_flags)
values (pg_temp.u(10), 'Studio', 'IT', 'EUR', 'Europe/Rome', pg_temp.u(1), 'vat_registered', '{"moneyTab": true, "invoicing": true}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status)
values (pg_temp.u(11), pg_temp.u(10), pg_temp.u(1), true, true, 'active');

select pg_temp.choose('cash', 'payment');
select pg_temp.invoice('CASH');
select pg_temp.choose('standard', 'invoice');
select pg_temp.invoice('CASH-CN', 'CASH');
select pg_temp.invoice('ISSUED');
select pg_temp.choose('cash', 'payment');
select pg_temp.invoice('ISSUED-CN', 'ISSUED');
select pg_temp.invoice('LATER');

select is(pg_temp.due('CASH'), 'payment', 'an invoice freezes the choice of its day');
select is(pg_temp.due('CASH-CN'), 'payment', 'its credit note keeps that rule after the business has left it');
select is(pg_temp.due('ISSUED-CN'), 'invoice', 'and a credit note of an invoice before the choice does not take the new one');
select is(pg_temp.due('LATER'), 'payment', 'a new invoice follows the choice of today');
select is(pg_temp.due('ISSUED'), 'invoice', 'an issued invoice does not change');
select is((select count(*)::int from public.invoices i where i.workspace_id = pg_temp.u(10) and i.legal_snapshot ->> 'fingerprint' is distinct from
             encode(extensions.digest(convert_to((i.legal_snapshot - 'fingerprint')::text, 'UTF8'), 'sha256'), 'hex')), 0, 'the fingerprint covers the rule');
select ok(not has_function_privilege('authenticated', 'public.invoice_legal_snapshot_credited(public.invoices)', 'execute')
          and not has_function_privilege('anon', 'public.invoice_legal_snapshot_credited(public.invoices)', 'execute'), 'the function stays closed to people');
select * from finish();
rollback;
