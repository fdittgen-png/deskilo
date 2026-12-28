-- SPDX-License-Identifier: AGPL-3.0-or-later
-- What the profiles of the kinds require, and what the change of two requirements did to the businesses that were there.
-- A profile holds every feature its features require. The quotes require the invoices without a month and the sites
-- require nothing: a business with quotes has those invoices from then on, one without is not touched, the saved
-- templates follow, and a business whose sites were hidden with its places has them switched off, not suddenly shown.
-- The migration ran before this file, so its three statements are written here once more, word for word, and run on rows
-- made here while the two requirements are what they were before. Rolled back.
begin;
select plan(15);

-- ── every profile is whole ──
-- each feature a kind switches on that has a requirement, up to the top, which the same profile does not switch on
create temp table lacking as
with recursive needs as (
  select k.code, e.key, r.parent from public.business_kinds k, jsonb_each(k.feature_profile) e
    join public.feature_registry_entries r on r.feature_key = e.key where e.value = 'true'::jsonb
  union
  select n.code, n.parent, r.parent from needs n join public.feature_registry_entries r on r.feature_key = n.parent)
select n.code, n.key, n.parent from needs n join public.business_kinds k on k.code = n.code
 where n.parent is not null and k.feature_profile -> n.parent is distinct from 'true'::jsonb;
select is((select string_agg(format('%s: %s needs %s', code, key, parent), ', ') from lacking), null, 'no profile holds a feature whose requirement it lacks');
select is((select parent from public.feature_registry_entries where feature_key = 'customerQuotes'), 'standaloneInvoicing', 'the quotes require the invoices without a month');
select is((select parent from public.feature_registry_entries where feature_key = 'multiSite'), null, 'the sites require nothing');

-- ── the countries with a till: test/tool/business_kinds_test.dart holds the app to this line ──
select is((select string_agg(c.code, ' ' order by c.code) from (select distinct country_code code from public.counter_country_operations) c
            where public.country_has_till(c.code)), 'DE ES FR GB', 'a shop has a till in these countries and in no other');

-- ── the businesses and templates as they were ──
update public.feature_registry_entries set parent = 'invoicing' where feature_key = 'customerQuotes';
update public.feature_registry_entries set parent = 'placeBooking' where feature_key = 'multiSite';

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00009761' || lpad(n::text, 4, '0'))::uuid;
$$;
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values (pg_temp.u(1), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'requirements@example.test', '', now(), now(), now());
insert into public.workspaces (id, name, country_code, currency_code, timezone, feature_flags, created_by) values
  (pg_temp.u(11), 'With quotes', 'FR', 'EUR', 'Europe/Paris', '{"moneyTab": true, "invoicing": true, "billingCustomers": true, "customerQuotes": true}', pg_temp.u(1)),
  (pg_temp.u(12), 'Without quotes', 'FR', 'EUR', 'Europe/Paris', '{"moneyTab": true, "invoicing": true, "billingCustomers": true}', pg_temp.u(1)),
  (pg_temp.u(13), 'Hidden sites', 'FR', 'EUR', 'Europe/Paris', '{"placeBooking": false, "multiSite": true}', pg_temp.u(1)),
  (pg_temp.u(14), 'Shown sites', 'FR', 'EUR', 'Europe/Paris', '{"placeBooking": true, "multiSite": true}', pg_temp.u(1));
create temp table flags_before as select id, feature_flags from public.workspaces where id in (pg_temp.u(11), pg_temp.u(12), pg_temp.u(13), pg_temp.u(14));
insert into public.workspace_templates (id, key, name, visibility, owner_workspace_id, configuration) values
  (pg_temp.u(21), 'zz_with_quotes_976', 'With quotes', 'private', pg_temp.u(11), '{"workspace": {"feature_flags": {"customerQuotes": true}}}'),
  (pg_temp.u(22), 'zz_without_quotes_976', 'Without quotes', 'private', pg_temp.u(12), '{"workspace": {"feature_flags": {"customerQuotes": false}}}');

select ok(public.feature_effective(pg_temp.u(11), 'customerQuotes') and not public.feature_effective(pg_temp.u(11), 'standaloneInvoicing'),
  'before: quotes work without the invoices without a month');
select ok(not public.feature_effective(pg_temp.u(13), 'multiSite'), 'before: the sites are hidden with the places');

-- the three statements of 1326_kind_first_day.sql, word for word
update public.workspaces w
   set feature_flags = coalesce(w.feature_flags, '{}'::jsonb) || '{"standaloneInvoicing": true}'::jsonb
 where public.feature_effective(w.id, 'customerQuotes') and not public.feature_effective(w.id, 'standaloneInvoicing');

update public.workspaces w
   set feature_flags = w.feature_flags || '{"multiSite": false}'::jsonb
 where public.feature_raw(coalesce(w.feature_flags, '{}'::jsonb), 'multiSite') and not public.feature_effective(w.id, 'multiSite');

update public.workspace_templates t
   set configuration = jsonb_set(t.configuration, '{workspace,feature_flags,standaloneInvoicing}', 'true'::jsonb)
 where t.configuration #> '{workspace,feature_flags,customerQuotes}' = 'true'::jsonb
   and t.configuration #> '{workspace,feature_flags,standaloneInvoicing}' is distinct from 'true'::jsonb;

update public.feature_registry_entries set parent = 'standaloneInvoicing' where feature_key = 'customerQuotes';
update public.feature_registry_entries set parent = null where feature_key = 'multiSite';

-- ── and after ──
select ok(public.feature_effective(pg_temp.u(11), 'customerQuotes'), 'a business with quotes keeps them');
select ok(public.feature_effective(pg_temp.u(11), 'standaloneInvoicing'), 'and has the invoices an offer ends in');
select is((select feature_flags from public.workspaces where id = pg_temp.u(12)), (select feature_flags from flags_before where id = pg_temp.u(12)),
  'a business without quotes is not touched');
select is((select feature_flags -> 'multiSite' from public.workspaces where id = pg_temp.u(13)), 'false'::jsonb, 'sites that were hidden with the places are switched off');
select ok(not public.feature_effective(pg_temp.u(13), 'multiSite'), 'and stay hidden');
select is((select feature_flags from public.workspaces where id = pg_temp.u(14)), (select feature_flags from flags_before where id = pg_temp.u(14)),
  'sites that were shown are not touched');
select ok(public.feature_effective(pg_temp.u(14), 'multiSite'), 'and stay shown');
select is((select configuration #> '{workspace,feature_flags,standaloneInvoicing}' from public.workspace_templates where id = pg_temp.u(21)), 'true'::jsonb,
  'a template with quotes has the invoices too');
select is((select configuration from public.workspace_templates where id = pg_temp.u(22)), '{"workspace": {"feature_flags": {"customerQuotes": false}}}'::jsonb,
  'a template without quotes is not touched');

select * from finish();
rollback;
