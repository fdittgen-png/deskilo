-- SPDX-License-Identifier: AGPL-3.0-or-later
--
-- A business without VAT says it is under the flat-rate regime for associations. Its invoices freeze that while it charges
-- no VAT and its country has the regime; a credit note says what its invoice said, also when that is nothing.
begin;
select plan(16);

create or replace function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select format('00000000-0000-4000-8000-0000569602%s', lpad(n::text, 2, '0'))::uuid
$f$;
-- a document as the app issues it; p_seller is the seller printed on it, p_credits the number it gives back
create or replace function pg_temp.invoice(p_number text, p_seller jsonb, p_credits text default null) returns void language sql as $f$
  insert into public.invoices (workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency, member_name,
                               workspace_name, issuer_name, signature, kind, issued_at, parties, credit_of_invoice_id)
  select pg_temp.u(10), pg_temp.u(11), pg_temp.u(11), p_number, p_number,
         jsonb_build_array(jsonb_build_object('kind', 'service', 'label', 'Quota', 'quantity', 1, 'amount_cents', x.cents, 'vat_percent', 0)),
         x.cents, 'EUR', 'M', 'W', 'M', 's', 'full', now(), case when p_seller is not null then jsonb_build_object('seller', p_seller) end,
         (select i.id from public.invoices i where i.number = p_credits)
    from (select case when p_credits is null then 10000 else -10000 end as cents) x
$f$;
create or replace function pg_temp.frozen(p_number text) returns text language sql stable as $f$
  select coalesce(legal_snapshot ->> 'flat_rate_regime', '-') from public.invoices where number = p_number
$f$;
-- what the business answers today
create or replace function pg_temp.choose(p_choice text) returns void language sql as $f$
  update public.workspaces set invoice_legal = jsonb_strip_nulls(jsonb_build_object('legal_form', 'APS', 'flat_rate_regime', p_choice)) where id = pg_temp.u(10)
$f$;
create or replace function pg_temp.as_user(p_user int) returns void language sql as $f$
  select set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(p_user), 'role', 'authenticated')::text, true),
         set_config('request.jwt.claim.sub', pg_temp.u(p_user)::text, true)
$f$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'flat-rate' || n || '@deskilo.test', '', now(), now(), now()
  from generate_series(1, 2) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, vat_regime, feature_flags)
values (pg_temp.u(10), 'Circolo', 'IT', 'EUR', 'Europe/Rome', pg_temp.u(1), 'exempt', '{"moneyTab": true, "invoicing": true}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status)
values (pg_temp.u(11), pg_temp.u(10), pg_temp.u(1), true, true, 'active'),
       (pg_temp.u(12), pg_temp.u(10), pg_temp.u(2), false, false, 'active');

select pg_temp.invoice('PLAIN', '{"country": "IT", "vat_regime": "exempt"}');
select pg_temp.choose('associations');
select pg_temp.invoice('CHOSEN', '{"country": "IT", "vat_regime": "exempt"}');
select pg_temp.invoice('OUTSIDE', '{"country": "IT", "vat_regime": "not_subject"}');
select pg_temp.invoice('REGISTERED', '{"country": "IT", "vat_regime": "vat_registered"}');
select pg_temp.invoice('MOVED', '{"country": "FR", "vat_regime": "exempt"}');
select pg_temp.invoice('NAMELESS', null);
select pg_temp.invoice('PLAIN-CN', '{"country": "IT", "vat_regime": "exempt"}', 'PLAIN');
select pg_temp.choose(null);
select pg_temp.invoice('CHOSEN-CN', '{"country": "IT", "vat_regime": "exempt"}', 'CHOSEN');

select is(pg_temp.frozen('PLAIN'), '-', 'a business that chose nothing freezes no regime');
select is(pg_temp.frozen('CHOSEN'), 'associations', 'an exempt business freezes its choice');
select is(pg_temp.frozen('OUTSIDE'), 'associations', 'and so does one outside VAT');
select is(pg_temp.frozen('REGISTERED'), '-', 'a seller that charges VAT carries no flat rate, whatever is stored');
select is(pg_temp.frozen('MOVED'), '-', 'a seller of a country without this regime carries none');
select is(pg_temp.frozen('NAMELESS'), 'associations', 'a document without a stated seller follows the business');
select is(pg_temp.frozen('PLAIN-CN'), '-', 'a credit note of an invoice without the choice does not take the new one');
select is(pg_temp.frozen('CHOSEN-CN'), 'associations', 'a credit note keeps the choice of its invoice after the business has left it');
select is((select count(*)::int from public.invoices i where i.workspace_id = pg_temp.u(10) and i.legal_snapshot ->> 'fingerprint' is distinct from
             encode(extensions.digest(convert_to((i.legal_snapshot - 'fingerprint')::text, 'UTF8'), 'sha256'), 'hex')), 0, 'the fingerprint covers the choice');

select throws_ok($$ select pg_temp.choose('guess') $$, '23514', null, 'an unknown regime is refused');
select is((select invoice_legal ->> 'legal_form' from public.workspaces where id = pg_temp.u(10)), 'APS', 'and the stored answers stay');

-- who may change it: whoever may change the other answers about tax
select pg_temp.as_user(2);
set local role authenticated;
update public.workspaces set invoice_legal = '{"flat_rate_regime": "associations"}' where name = 'Circolo';
reset role;
select is((select invoice_legal ->> 'flat_rate_regime' from public.workspaces where id = pg_temp.u(10)), null, 'a plain member changes nothing');
select pg_temp.as_user(1);
set local role authenticated;
update public.workspaces set invoice_legal = '{"flat_rate_regime": "associations"}' where name = 'Circolo';
reset role;
select is((select invoice_legal ->> 'flat_rate_regime' from public.workspaces where id = pg_temp.u(10)), 'associations', 'the owner chooses it');

select is((select count(*)::int from public.tax_reference where domain = 'exemption_text' and key = 'exempt_associations'), 1, 'one country has this regime');
select is((select value ->> 'text' from public.tax_reference where domain = 'exemption_text' and country = 'IT' and key = 'exempt_associations'),
          'Operazione senza applicazione dell''IVA ai sensi dell''art. 86, D.Lgs. 117/2017.', 'its note names the article');
select ok((select not confirmed and source like '%RF21%' from public.tax_reference where key = 'exempt_associations'), 'with its source, not confirmed by a professional');
select * from finish();
rollback;
