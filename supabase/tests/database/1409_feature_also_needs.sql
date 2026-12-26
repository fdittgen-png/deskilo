-- SPDX-License-Identifier: AGPL-3.0-or-later
-- A function without one of the functions it needs is off, as it is without its parent. A business that works with such a
-- function when the needs become known loses nothing: what nobody chose is switched on; what the owner switched off stays off
-- under a mark that keeps the function on until the answer; a function without records is off with its need. The mark is the
-- state of one business: no file, template, twin, house or copy carries it, and no caller writes it. Rolled back.
begin;
select plan(58);

create function pg_temp.u(p_n int) returns uuid language sql immutable as $f$
  select ('00000000-0000-4000-8000-0000547' || lpad(p_n::text, 5, '0'))::uuid $f$;
-- p_keys with everything they stand under and need, switched on
create function pg_temp.with_all(variadic p_keys text[]) returns jsonb language sql stable as $f$
  with recursive up(key) as (
    select unnest(p_keys)
    union
    select n.key from up join public.feature_registry_entries e on e.feature_key = up.key
      cross join lateral unnest(array_append(e.also_needs, e.parent)) n(key) where n.key is not null)
  select jsonb_object_agg(key, true) from up $f$;
create function pg_temp.flags(p_n int) returns jsonb language sql stable as $f$
  select feature_flags from public.workspaces where id = pg_temp.u(p_n) $f$;
create function pg_temp.is_on(p_n int, p_key text) returns boolean language sql stable as $f$
  select public.feature_effective(pg_temp.u(p_n), p_key) $f$;
-- the marks a set of switches carries
create function pg_temp.marks(p_flags jsonb) returns text language sql stable as $f$
  select coalesce(string_agg(key || '=' || value, ',' order by key collate "C"), '') from jsonb_each(p_flags) where key ~ 'WithoutNeeds$' $f$;

-- ── a function and its needs ──
select is(public.feature_effective_in(pg_temp.with_all('sessionPasses') || '{"standaloneInvoicing": false}', 'sessionPasses'), false,
  'passes without invoices are off');
select is(public.feature_effective_in(pg_temp.with_all('sessionPasses') || '{"invoiceCreditNotes": false}', 'sessionPasses'), false,
  'and without credit notes');
select is(public.feature_effective_in(pg_temp.with_all('sessionPasses') - 'invoiceCreditNotes', 'sessionPasses'), false,
  'a need nobody chose is off');
select is(public.feature_effective_in(pg_temp.with_all('sessionPasses'), 'sessionPasses'), true, 'with both they are on');
select is(public.feature_effective_in(pg_temp.with_all('sessionPasses') || '{"sessions": false}', 'sessionPasses'), false,
  'the parent counts as before');
select is((select string_agg(e.feature_key || ':' || array_to_string(e.also_needs, '+'), ' ' order by e.feature_key collate "C")
             from public.feature_registry_entries e where e.also_needs is not null),
  'customerItemCodes:stockManagement customerQuotes:billingCustomers salesOrders:standaloneInvoicing '
  || 'serviceFulfilment:standaloneInvoicing sessionPasses:invoiceCreditNotes+standaloneInvoicing spaceRental:moneyTab stockReceiving:purchaseOrders+purchases',
  'the functions with needs');
select is((select count(*)::int from public.feature_registry_entries e cross join lateral unnest(array_append(e.also_needs, e.parent)) n(key)
            where e.also_needs is not null and n.key is not null
              and public.feature_effective_in(pg_temp.with_all(e.feature_key) || jsonb_build_object(n.key, false), e.feature_key)),
  0, 'each of them is off without its parent and without each need');
select is((select count(*)::int from public.feature_registry_entries e
            where not public.feature_effective_in(pg_temp.with_all(e.feature_key), e.feature_key)),
  0, 'every function of the registry is on with everything it needs');
select is(public.feature_effective_in(pg_temp.with_all('stockReceiving') || '{"moneyTab": false}', 'stockReceiving'), false,
  'what a need stands under counts too');
select is(public.feature_registry() -> 'customerQuotes',
  '{"parent": "standaloneInvoicing", "default": false, "core": false, "also_needs": ["billingCustomers"]}'::jsonb,
  'the registry says the needs');
select is(public.feature_registry() -> 'moneyTab' ? 'also_needs', false, 'and leaves them out where there are none');

-- ── what the registry refuses ──
select throws_ok($$update public.feature_registry_entries set also_needs = '{}' where feature_key = 'moneyTab'$$, '23514', null,
  'an empty list of needs is refused');
select throws_ok($$update public.feature_registry_entries set also_needs = array['moneyTab'] where feature_key = 'moneyTab'$$, '23514', null,
  'a function that needs itself is refused');
select is((select count(*)::int from public.feature_registry_entries e cross join lateral unnest(e.also_needs) n(key)
            where not exists (select 1 from public.feature_registry_entries k where k.feature_key = n.key)),
  0, 'every need is a function of the registry');
select is((with recursive edge(low, high) as (
             select e.feature_key, n.key from public.feature_registry_entries e
               cross join lateral unnest(array_append(e.also_needs, e.parent)) n(key) where n.key is not null
           ), above(low, high) as (select * from edge union select a.low, e.high from above a join edge e on e.low = a.high)
           select count(*)::int from above where low = high), 0, 'nobody waits for itself over parents and needs');
select is((select count(*)::int from public.feature_registry_entries where feature_key ~ 'WithoutNeeds$'), 0,
  'no function is called like a mark');
insert into public.feature_registry_entries (feature_key, parent, default_on, core, also_needs) values
 ('ringOne', null, false, false, array['ringTwo']), ('ringTwo', 'ringOne', false, false, null);
select throws_ok($$select public.feature_effective_in('{"ringOne": true, "ringTwo": true}', 'ringOne')$$, 'XX000', null,
  'a circle over a need and a parent is refused, not followed for ever');
delete from public.feature_registry_entries where feature_key in ('ringOne', 'ringTwo');

-- ── the mark in the resolver ──
select is(public.feature_effective_in(pg_temp.with_all('sessionPasses') || '{"standaloneInvoicing": false, "sessionPassesWithoutNeeds": true}', 'sessionPasses'),
  true, 'under its mark a function is on without its needs');
select is(public.feature_effective_in(pg_temp.with_all('sessionPasses') || '{"sessions": false, "sessionPassesWithoutNeeds": true}', 'sessionPasses'),
  false, 'but not without its parent');
select is(public.feature_effective_in(pg_temp.with_all('sessionPasses', 'salesOrders') || '{"standaloneInvoicing": false, "sessionPassesWithoutNeeds": true}', 'salesOrders'),
  false, 'and the mark of one function is nothing for another');
select is(public.feature_effective_in('{"sessionPassesWithoutNeeds": true}', 'sessionPassesWithoutNeeds'), false, 'the mark is no function');

-- ── the businesses of the upgrade ──
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values (pg_temp.u(1), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'owner@needs.test', '', now(), now(), now());
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags)
select pg_temp.u(n), 'SECRET-NAME-' || n, 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), f
  from (values
    -- 10: every function in use, no need ever chosen
    (10, pg_temp.with_all('sessionPasses', 'customerQuotes', 'stockReceiving', 'salesOrders', 'serviceFulfilment', 'customerItemCodes')
         - array['standaloneInvoicing', 'invoiceCreditNotes', 'purchases', 'purchaseOrders'] || '{"stockManagement": true}'),
    -- 11: quotes in use, the customers on file switched off by the owner
    (11, pg_temp.with_all('customerQuotes', 'workspaceLibrary') || '{"billingCustomers": false}'),
    -- 12: passes in use, one need never chosen and the other switched off
    (12, pg_temp.with_all('sessionPasses') - 'invoiceCreditNotes' || '{"standaloneInvoicing": false}'),
    -- 13: orders switched on and never used
    (13, pg_temp.with_all('salesOrders') - 'standaloneInvoicing'),
    -- 14: orders were used, and are switched off
    (14, pg_temp.with_all('salesOrders') || '{"standaloneInvoicing": false, "salesOrders": false}'),
    -- 15: orders in use and nothing missing
    (15, pg_temp.with_all('salesOrders')),
    -- 16: receiving in use, purchase orders switched off
    (16, pg_temp.with_all('stockReceiving') || '{"purchaseOrders": false}'),
    -- 17: codes of customers in use, the stock switched off
    (17, pg_temp.with_all('customerItemCodes') || '{"stockManagement": false}')) b(n, f);
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status)
select pg_temp.u(100 + n), pg_temp.u(n), pg_temp.u(1), true, true, 'active' from generate_series(10, 17) n;
-- a record is a row of its business here: what else it points to plays no part in the upgrade
do $bare$
declare
  c record;
  t text;
begin
  foreach t in array array['session_entitlements', 'customer_quotes', 'stock_receipt_allocations', 'customer_orders', 'service_fulfilments', 'customer_item_codes'] loop
    execute format('alter table public.%I disable trigger user', t);
    execute format('alter table public.%I enable trigger zz_system_columns_stamp', t);
    for c in select conname from pg_constraint where conrelid = ('public.' || t)::regclass and contype = 'f' loop
      execute format('alter table public.%I drop constraint %I', t, c.conname);
    end loop;
  end loop;
end $bare$;
insert into public.session_entitlements (workspace_id, member_id, product_id, product, valid_from, state, source_kind, granted_by_member_id)
values (pg_temp.u(12), pg_temp.u(112), gen_random_uuid(), '{}', '2026-01-01', 'active', 'grant', pg_temp.u(112));
insert into public.customer_quotes (workspace_id, subject_member_id) select pg_temp.u(n), pg_temp.u(100 + n) from unnest(array[10, 11]) n;
insert into public.customer_orders (workspace_id, subject_member_id) select pg_temp.u(n), pg_temp.u(100 + n) from unnest(array[10, 14, 15]) n;
insert into public.service_fulfilments (id, workspace_id, subject_member_id, source_kind, source_id, source_line_id, scope)
values (pg_temp.u(20), pg_temp.u(10), pg_temp.u(110), 'direct', pg_temp.u(20), pg_temp.u(20), '{}');
insert into public.customer_item_codes (workspace_id, customer_id, item_id, code, kind)
values (pg_temp.u(17), pg_temp.u(117), gen_random_uuid(), 'C-1', 'reference');
insert into public.stock_receipt_allocations (workspace_id, receipt_id, receipt_line_id, order_line_id, item_id, entered_unit,
  entered_quantity, factor_num, factor_den, inventory_quantity, lot_id, location_id, movement_id, command_request_id, part)
values (pg_temp.u(16), pg_temp.u(30), pg_temp.u(30), pg_temp.u(30), pg_temp.u(30), 'piece', 1, 1, 1, 1, pg_temp.u(30), pg_temp.u(30),
  pg_temp.u(30), pg_temp.u(30), 1);

create temp table before_upgrade as select id, feature_flags from public.workspaces;
-- BEGIN UPGRADE 1409_feature_also_needs.sql
-- Every business where a function was on until now and is off with its need, with what is done about it:
--   switched_on  records exist and nobody ever chose what is missing: what is missing is switched on
--   marked       records exist and the owner switched something of it off: everything works on until the owner has answered
--   off          no records: the function is off with its need, and its own switch stays as it is
create or replace function pg_temp.features_without_need()
returns table (workspace_id uuid, feature text, missing text[], outcome text) language sql stable as $f$
  with recursive records(feature, workspace_id) as (
    -- a membership of the space stands in the same table as 'migrated': it is no pass somebody sold or gave
    select 'sessionPasses', r.workspace_id from public.session_entitlements r where r.source_kind <> 'migrated'
    union select 'customerQuotes', r.workspace_id from public.customer_quotes r
    union select 'stockReceiving', r.workspace_id from public.stock_receipt_allocations r
    union select 'salesOrders', r.workspace_id from public.customer_orders r
    union select 'serviceFulfilment', r.workspace_id from public.service_fulfilments r
    union select 'customerItemCodes', r.workspace_id from public.customer_item_codes r
  ), above(feature, key) as (
    select e.feature_key, n.key from public.feature_registry_entries e cross join lateral unnest(e.also_needs) n(key)
    union
    select a.feature, n.key from above a
      join public.feature_registry_entries e on e.feature_key = a.key
      cross join lateral unnest(array_append(e.also_needs, e.parent)) n(key)
     where n.key is not null
  ), waiting as (
    select w.id, k.feature, w.feature_flags as flags,
           (select array_agg(a.key order by a.key collate "C") from above a
             where a.feature = k.feature and not public.feature_raw(w.feature_flags, a.key)) as missing,
           exists (select 1 from records r where r.feature = k.feature and r.workspace_id = w.id) as used
      from public.workspaces w cross join (select e.feature_key as feature from public.feature_registry_entries e where e.also_needs is not null) k
     where public.feature_effective_in(w.feature_flags || jsonb_build_object(k.feature || 'WithoutNeeds', true), k.feature)
       and public.feature_available_in(w.country_code, k.feature)
       and not public.feature_effective_in(w.feature_flags, k.feature)
  )
  select w.id, w.feature, w.missing,
         case when not w.used then 'off'
              when exists (select 1 from unnest(w.missing) m(key) where jsonb_typeof(w.flags -> m.key) = 'boolean') then 'marked'
              else 'switched_on' end
    from waiting w
   order by w.id, w.feature collate "C";
$f$;
revoke execute on function pg_temp.features_without_need() from public, anon;
do $data$
declare
  r record;
begin
  perform set_config('deskilo.feature_marks', 'write', true);
  -- One look at the switches as they were: what one function brings on does not change what is said of the next.
  for r in select * from pg_temp.features_without_need() loop
    raise notice 'business % function %: % (%)', r.workspace_id, r.feature, r.outcome, array_to_string(r.missing, ', ');
    if r.outcome = 'switched_on' then
      update public.workspaces w
         set feature_flags = w.feature_flags || (select jsonb_object_agg(m.key, true) from unnest(r.missing) m(key))
       where w.id = r.workspace_id;
    elsif r.outcome = 'marked' then
      update public.workspaces w
         set feature_flags = w.feature_flags || jsonb_build_object(r.feature || 'WithoutNeeds', true)
       where w.id = r.workspace_id;
    end if;
  end loop;
  perform set_config('deskilo.feature_marks', '', true);
end $data$;
-- END UPGRADE
-- what the step said of each business: read again on the switches as they were
create temp table after_upgrade as select id, feature_flags from public.workspaces;
create temp table said (business uuid, feature text, missing text, outcome text);
create function pg_temp.said(p_n int) returns text language sql stable as $f$
  select string_agg(feature || ' ' || outcome || ' ' || missing, ', ' order by feature collate "C") from said where business = pg_temp.u(p_n) $f$;
select set_config('deskilo.feature_marks', 'write', true);
update public.workspaces w set feature_flags = b.feature_flags from before_upgrade b where b.id = w.id;
insert into said select workspace_id, feature, array_to_string(missing, '+'), outcome from pg_temp.features_without_need();
update public.workspaces w set feature_flags = a.feature_flags from after_upgrade a where a.id = w.id;
select set_config('deskilo.feature_marks', '', true);

select is(pg_temp.said(10), 'salesOrders switched_on standaloneInvoicing, serviceFulfilment switched_on standaloneInvoicing, '
  || 'sessionPasses off invoiceCreditNotes+standaloneInvoicing, stockReceiving off purchaseOrders+purchases',
  'what nobody chose is brought on for what is in use');
select is(pg_temp.flags(10) - 'standaloneInvoicing', (select feature_flags from before_upgrade where id = pg_temp.u(10)),
  'the need is the one switch that changed');
select is(array[pg_temp.is_on(10, 'salesOrders'), pg_temp.is_on(10, 'serviceFulfilment'), pg_temp.is_on(10, 'sessionPasses'), pg_temp.is_on(10, 'stockReceiving')],
  array[true, true, false, false], 'what is in use works on, what was never used is off with its need');
select is(pg_temp.flags(10) -> 'sessionPasses', 'true'::jsonb, 'and its own switch stays on');
select is(pg_temp.said(11), 'customerQuotes marked billingCustomers', 'a need the owner switched off is not turned round');
select is(pg_temp.flags(11), (select feature_flags || '{"customerQuotesWithoutNeeds": true}' from before_upgrade where id = pg_temp.u(11)),
  'the mark is all that is written');
select is(array[pg_temp.is_on(11, 'customerQuotes'), pg_temp.is_on(11, 'billingCustomers')], array[true, false], 'the quotes work on');
select is(pg_temp.said(12), 'sessionPasses marked invoiceCreditNotes+standaloneInvoicing', 'one need switched off by the owner is enough for the mark');
select is(pg_temp.flags(12) ? 'invoiceCreditNotes', false, 'and then nothing is switched on');
select is(pg_temp.said(13), 'salesOrders off standaloneInvoicing', 'without records nothing is brought on');
select is(pg_temp.flags(13), (select feature_flags from before_upgrade where id = pg_temp.u(13)), 'and nothing is written');
select is((select count(*)::int from said where business in (pg_temp.u(14), pg_temp.u(15))), 0,
  'a business with the function off, or with nothing missing, is not touched');
select is(pg_temp.said(16), 'stockReceiving marked purchaseOrders', 'deliveries put into stock are records of receiving');
select is(pg_temp.said(17), 'customerItemCodes marked stockManagement', 'and the codes of customers records of theirs');
select is((select string_agg(distinct outcome, ',') from pg_temp.features_without_need()), 'off',
  'the same step again finds nothing to switch on and nothing to mark');

-- ── who writes the mark, and what takes it away ──
create function pg_temp.set_flags(p_n int, p_flags jsonb) returns jsonb language plpgsql as $f$
declare
  v jsonb;
  v_business uuid := pg_temp.u(p_n);
begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(1), 'role', 'authenticated')::text, true);
  set local role authenticated;
  v := public.set_feature_flags(v_business, p_flags);
  reset role;
  return v;
end $f$;
select is(pg_temp.marks(pg_temp.set_flags(11, '{"chat": true}')), 'customerQuotesWithoutNeeds=true', 'another switch leaves the question open');
select is(pg_temp.marks(pg_temp.set_flags(11, '{"customerQuotesWithoutNeeds": false}')), 'customerQuotesWithoutNeeds=true',
  'nobody takes the mark away without an answer');
select is(pg_temp.marks(pg_temp.set_flags(13, '{"salesOrdersWithoutNeeds": true}')), '', 'and nobody writes one');
select is(pg_temp.marks(pg_temp.set_flags(12, '{"standaloneInvoicing": true}')), 'sessionPassesWithoutNeeds=true',
  'one of two needs is half an answer');
select is(pg_temp.marks(pg_temp.set_flags(12, '{"invoiceCreditNotes": true}')), '', 'with all needs on the question is answered');
select is(pg_temp.is_on(12, 'sessionPasses'), true, 'and the passes stay on');
select is(pg_temp.marks(pg_temp.set_flags(16, '{"stockReceiving": false}')), '', 'so it is with the function off');
select is(pg_temp.is_on(16, 'purchaseOrders'), false, 'which switches nothing else');
select is(array[pg_temp.set_flags(16, '{"stockReceiving": true}') ->> 'stockReceiving', pg_temp.is_on(16, 'stockReceiving')::text],
  array['true', 'false'], 'switched on again it needs its needs like any other');

-- ── no file, copy, template or twin carries it ──
select is(pg_temp.marks(public.resolved_feature_flags('{"customerQuotesWithoutNeeds": true, "someOlderKey": true}')), '',
  'the switches of a file are without the mark');
select is(public.resolved_feature_flags('{"customerQuotesWithoutNeeds": true, "someOlderKey": true}') -> 'someOlderKey', 'true'::jsonb,
  'and keep every other key they do not know');
select is(pg_temp.marks(public.imported_feature_flags('{"customerQuotesWithoutNeeds": true, "customerQuotes": true}')), '',
  'a file that brings one leaves it behind');
select set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(1), 'role', 'authenticated')::text, true);
create temp table saved as select public.export_workspace_configuration(pg_temp.u(11)) as configuration;
select is(pg_temp.marks(configuration -> 'workspace' -> 'feature_flags'), '', 'a saved configuration of a marked business has no mark') from saved;
do $ways$
begin
  perform public.import_workspace_configuration(pg_temp.u(13),
    (select jsonb_set(configuration, '{workspace,feature_flags,customerQuotesWithoutNeeds}', 'true') from saved), 'merge');
  perform public.import_workspace_configuration(pg_temp.u(11), (select configuration from saved), 'merge');
  perform set_config('t.template', public.save_workspace_as_template(pg_temp.u(11), 'marked', 'Marked')::text, true);
  perform set_config('t.new', public.create_workspace('Fresh', 'FR', 'EUR', 'Europe/Paris', 'dev', true,
    '{"customerQuotes": true, "standaloneInvoicing": true, "customerQuotesWithoutNeeds": true}')::text, true);
end $ways$;
select is(pg_temp.marks(pg_temp.flags(13)), '', 'nor does the business that takes the file in, though the file was written by hand');
select is(pg_temp.marks(pg_temp.flags(11)), 'customerQuotesWithoutNeeds=true',
  'a marked business that takes in the switches it has is asked as before');
select is((select string_agg(pg_temp.marks(t.configuration -> 'workspace' -> 'feature_flags'), '') from public.workspace_templates t where t.key like 'marked%'),
  '', 'a template of a marked business has none');
select is((select count(*)::int from public.workspaces w where w.name like 'Fresh%' and pg_temp.marks(w.feature_flags) <> ''), 0,
  'a new business and its twin start without one');
select is((select count(*)::int from public.workspaces w where w.name like 'Fresh%' and w.feature_flags ? 'customerQuotes'), 2,
  'and have the switches they were given');

-- ── what the catalogue switches on ──
create function pg_temp.lacks(p_flags jsonb) returns text language sql stable as $f$
  select string_agg(e.feature_key || ' without ' || n.key, ', ' order by e.feature_key collate "C", n.key collate "C")
    from public.feature_registry_entries e cross join lateral unnest(e.also_needs) n(key)
   where coalesce((p_flags ->> e.feature_key)::boolean, false) and not coalesce((p_flags ->> n.key)::boolean, false) $f$;
select is((select string_agg(k.code || ': ' || pg_temp.lacks(k.feature_profile), '; ' order by k.code collate "C") from public.business_kinds k),
  null, 'a kind of business that switches a function on switches its needs on');
select is((select string_agg(t.key || ': ' || pg_temp.lacks(t.configuration -> 'workspace' -> 'feature_flags'), '; ' order by t.key collate "C")
             from public.workspace_templates t where t.owner_workspace_id is null),
  null, 'and so does every ready-made template');

-- ── the app and the server agree ──
-- 20 sets of switches, a coin for every function and every mark: the first digit of the md5 of "set:key". Beside each function
-- the sets it is on in, a bit for each. The app works the same table out from its own registry and reads it here
-- (test/features/workspace/feature_also_needs_test.dart, which prints the lines anew when they have to change).
create temporary table agreed on commit drop as
  select m[1] as key, m[2] as sets from regexp_matches($agreed$
accessorySupplements 24e3c  accountingBook 26cb8  accountingConnectors 248b0  accountingExportProfiles 248b0  accountingPeriods 26cb8
adminInvoicing 22cbc  adminLevelAssign b2f38  adminSeatBlocking f6f78  assetRegister 2ea2c  autoCheckInOut 2cf78  availabilitySearch 7fdff
badgeSignIn 7acb7  bankImport 26c98  biReportDesigner fdeff  billingCustomers 22cb4  bookForOthers 6bffe  bookingGate 3cb79  bookingPolicies bcbfb
businessesSummary bbdfc  calendarFileExport bbf7f  calendarHub 3aeba  calendarTab 3eeba  calendarValidations 3aeba  calendarViews 2acba
capacityKpi bed7a  captureProtection 3ce3c  carnets 268b4  clientRecords feffe  coOwner fbf3f  configurableSettings b5fff  configurationTransfer 65ebe
counterCashReasons 20c10  counterEmbeddedTerminal 20c80  counterIscaFr 20c90  counterOfflineCash 20c10  counterReceiptPrinter 20c90
counterReceipts 20c90  counterStockOnKeys 20c90  counterTagSales 20c10  counterTillLayout 20c90  counterTillSessions 20c90  counterTseDe 20890
customFields ebfde  customRoles faffa  customerItemCodes 22cb4  customerQuotes 20c94  dataAccessLog 2fe3c  dataExport edffe  dataReport 65cf2
dataTakeOn b7c3a  decisionSurface 3ff3f  deletionRequests fb7fb  deliveryCharges 22c30  demoMode 5ffe6  deployments 3dc7b  documents b4d7f
dunning 22cac  einvoiceCustomerDelivery 22cb8  employees 7ffbc  environmentPairs 3dc7f  eventsTab fbff9  expenseCategories b3fd7
expenseRepartition 22c3c  expenseRepartitionWizard 2283c  externalRooms 32f30  financeFaces 2ddbc  foreignCurrencyPurchases 2eabd  formHelpHints 3eebd
goodsDelivery 2cc25  guestParticipation 7eb72  guestPasses 268bc  holidayImport 2febf  inputVat 20430  instanceWizard 7bcb7
invoiceAddressWindow 26c3c  invoiceCreditNotes 20c3c  invoiceEmail 20c34  invoiceJourney 268b8  invoicePdfTemplate 26c24  invoiceSettlement 22cb8
invoicing 26cbc  invoicingWizard 22cbc  kioskEnrolment 66ebd  kioskMemberPhotos 7fe34  kioskMode 7febf  letterStandard 00824  levelBooking b2f38
mainActivitiesOrder df7bb  managedProfileAccess 3c8b4  managedProfiles 3cdb6  mcpAccess fcfbd  meetingRooms 78f38  memberAbsences f7f7d
memberAccountMenu fbfb4  memberDataExport ffe7e  memberEnvironments 39c7a  memberGettingStarted 3dfff  memberNotifications bcebd  memberOrigin 6cd2c
memberPage 1cc30  memberPaymentTerms 24cbc  memberReports 265bd  membersDirectory 7cfbe  messageForwarding 3cc28  messageGestures 7efff
messageMentions 38ea5  messagesHub f8f3f  moneyTab 2ffbd  mtdSubmission 24c30  multiSite f7f36  navigationStyle fff2f  nfcBadges 7bebf
nfcSeatTags fed7a  notificationGrouping a98e8  numberSequences 268bc  oneTimeCustomers 22830  onlinePayments 2efbc  organisation b4ffd  parking bed3a
paymentReminders 228a4  paymentTermProfiles 24cbc  pdfExport b7dfc  performanceTraces ffff4  personalInfo 73e77  personalShell 7ff3f
placeBooking fef7a  placeFeedback 9ef7a  planDecor ace38  planMemberPhotos 9ef3a  planObjectDelete bef3a  premisesLease 2fe24  priceNegotiations 2fd2d
privacyRecords b5e3a  projectSchedule 20cbc  projectTime 20cbc  promotions 2ce25  publicHolidays ffebf  publicListings fbffd  purchaseAnalytics 2ea3d
purchaseOrders 2e8bc  purchases 2eabd  pushNotifications 7febf  qrBadges 3be2f  quickSearch efffb  recapitulativeStatement 24c30
recordingPrivacy c5bfb  regionalFormats efc73  reminderEmail 22c84  reportDesignExchange 24c24  reportDesigner 24c24  reportLayouts 20824
reportTexts 20c24  richMessageRefs bcc3d  roleAssignment 2ed4c  roleManagement befee  salesOrders 22c30  salesTax 248b8  scheduledExpenses 2feb4
seatDayTimeline fcf72  seriesBooking 9ff7f  serviceCategories 28ab5  serviceFulfilment 20cb4  services 2ceb5  sessionAppointments 2cea1
sessionFreelanceFees 28ea1  sessionNotices 08ea0  sessionPasses 20420  sessionRequests 20aa0  sessionRoomHire 0cea0  sessionRoomReservations 0cea0
sessions 2cea1  settlementFold 22c38  setupGuide fbeee  singleRoomLevelNames feb7a  spaceInquiries ffbf1  spaceQrCodes faf6a  spaceRental ba938
standaloneInvoicing 20cbc  stockCountReasons 24c34  stockCounts 2cc35  stockCycleCounts 20c34  stockExpiryReport 28cb5  stockHandlingUnits 2ccb5
stockItemGroups 2ccb5  stockLabels 2cca5  stockLots 2cc24  stockManagement 2ccb5  stockReceiving 28834  stockReorder 2ccb5  stockReturns 28ca5
stockScanning 2cca4  stockTagReads 24c31  stockTags 24c31  stockTakeOut 2cc35  subscriptionInvoices 26c3c  supplierContacts 24e30
supplyClassification 24c34  supplyExpenses 2ceb4  taskRecorder fffbf  tillCategories 20c90  uiAnimations febbc  uniqueMonograms 3f7f6
unitsOfMeasure 7fcf4  usageInvoices 22c9c  usageRecords 22cb8  usageReport 22cb8  useCatalogue 28eb1  validationChain f7eff  validationScopes fdaff
vatCounterparty 26c34  vatDeclarations 24c30  vatFilingProfiles 24c30  vatGroups 26834  vatManagement 26c34  vatRateHistory 22834  vatReport 24c10
viesVerification 24c34  webMcp 7cdbd  whatsappIntegration 3cd3a  workingHours fbaff  workspaceBranding 9fd7f  workspaceLibrary 7bff3
workspaceOverview d4bbe  workspaceStatus 26c38  workspaceVocabulary 7cfaf
$agreed$, '(\w+) ([0-9a-f]{5})', 'g') m;
create temporary table switches on commit drop as
  select s.n, (select jsonb_object_agg(k.key, ('x' || left(md5(s.n || ':' || k.key), 1))::bit(4)::int < k.chances)
                 from (select e.feature_key as key, 10 + s.n % 6 as chances from public.feature_registry_entries e
                       union all select e.feature_key || 'WithoutNeeds', 4 from public.feature_registry_entries e) k) as flags
    from generate_series(0, 19) s(n);
select cmp_ok((select count(*)::int from agreed), '>=', 225, 'every function of the registry is compared');
select is((select string_agg(a.key || ' ' || o.sets, ', ' order by a.key collate "C") from agreed a
             cross join lateral (select lpad(to_hex(coalesce(sum((1 << s.n)) filter (where public.feature_effective_in(s.flags, a.key)), 0)), 5, '0') as sets
                                   from switches s) o
            where o.sets <> a.sets),
  null, 'the app and the server have the same functions on for each of 20 sets of switches');

select * from finish();
rollback;
