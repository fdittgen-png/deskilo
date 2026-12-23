-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: transforming
-- apps: additive
-- (the profiles of the seven kinds, two feature rows, one level of the setup, one new internal function; two functions keep
--  their arguments and answer one field more. An app of the last release shows the longer proposal and applies it. It lists
--  the sites under the places as before, and the switch it writes works without them. A person who switches the quotes on in
--  it also needs the invoices without a month on, which a business that has quotes today has after this file)
--
-- A business does the first day of its kind after one yes.
--   * The profile of a kind now holds everything its first day needs and everything those features require: a studio sells a
--     pass with its invoice, a shop orders from a supplier and opens its till, a service company invoices a customer.
--   * A till is proposed to every shop and switched on only where the country has one (counter_country_operations): the
--     answer names what was left off. An app that sends it all the same leaves it off too.
--   * supplier_guard opens with the purchases or the supply expenses: a shop set up before has the first of the two alone.
--   * An offer ends in an invoice without a month, so the quotes require those invoices; where the quotes work today they
--     are switched on, and nobody loses the quotes. The saved templates follow the same way.
--   * A second address needs no places to book. A business whose sites were hidden with its places keeps them switched off.
-- No other business changes: a profile is only read when an owner is offered it.

-- ── the businesses and the templates that exist, before the requirements move ──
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

-- ── the features ──
-- BEGIN FEATURE REGISTRY ROWS (dart run tool/build_feature_registry_sql.dart)
insert into public.feature_registry_entries (feature_key, parent, default_on, core, countries) values
('multiSite', null, false, false, null),
('customerQuotes', 'standaloneInvoicing', false, false, null)
on conflict (feature_key) do update set parent = excluded.parent, default_on = excluded.default_on, core = excluded.core, countries = excluded.countries;
-- END FEATURE REGISTRY ROWS

-- the saved templates read the same two requirements
-- BEGIN TEMPLATE FIELD ROWS (dart run tool/build_template_field_registry_sql.dart)
insert into public.template_field_entries (field_id, entry) values
('workspace.feature_flags.customerQuotes', '{"entity":"features","type":"boolean","portability":"literal","absent":"registry_default","depends_on":["workspace.feature_flags.standaloneInvoicing"],"process":"billingPayments"}'),
('workspace.feature_flags.multiSite', '{"entity":"features","type":"boolean","portability":"literal","absent":"registry_default","process":"spaceManagement"}')
on conflict (field_id) do update set entry = excluded.entry;
-- END TEMPLATE FIELD ROWS

-- the levels of the setup: the sites are offered with the running of the business, no longer with its places
-- restates 1286
create or replace function public.setup_level_catalogue()
returns jsonb language sql immutable set search_path = public as $fn$
  select $json${"processes":[{"process":"bookings","levels":[{"level":"none","features":[],"needs":[]},{"level":"simple","features":["seriesBooking","bookForOthers","spaceQrCodes","workingHours","planObjectDelete","bookingPolicies","seatDayTimeline","bookingGate","singleRoomLevelNames","calendarFileExport","placeFeedback","planDecor","placeBooking"],"needs":[]},{"level":"resources","features":["adminSeatBlocking","levelBooking","adminLevelAssign","planMemberPhotos","publicHolidays","holidayImport","guestParticipation","meetingRooms","parking","externalRooms","spaceRental"],"needs":[]},{"level":"measured","features":["kioskMode","nfcBadges","autoCheckInOut","nfcSeatTags","qrBadges","kioskMemberPhotos","badgeSignIn","capacityKpi","kioskEnrolment"],"needs":[]}]},{"process":"community","levels":[{"level":"basic","features":["calendarTab","eventsTab","pushNotifications","membersDirectory","memberNotifications","deletionRequests","roleManagement","notificationGrouping","calendarHub","richMessageRefs","personalInfo","messageGestures","calendarViews","messagesHub","memberPage","messageForwarding","captureProtection","roleAssignment","messageMentions"],"needs":[]},{"level":"organised","features":["whatsappIntegration","coOwner","validationScopes","validationChain","calendarValidations","managedProfiles","managedProfileAccess","memberOrigin","customRoles","customFields","clientRecords"],"needs":[]}]},{"process":"money","levels":[{"level":"none","features":[],"needs":[]},{"level":"statements","features":["moneyTab","services","accessorySupplements","memberReports","dataAccessLog","financeFaces","priceNegotiations","serviceCategories","promotions"],"needs":[]},{"level":"invoices","features":["invoicing","adminInvoicing","invoicePdfTemplate","invoiceAddressWindow","dunning","paymentReminders","usageRecords","reportDesignExchange","reportLayouts","numberSequences","workspaceStatus","memberPaymentTerms","reportTexts","usageReport","letterStandard","subscriptionInvoices","usageInvoices","invoiceSettlement","invoiceJourney","reportDesigner","invoicingWizard","settlementFold","carnets","guestPasses","reminderEmail","invoiceEmail","standaloneInvoicing","billingCustomers","customerQuotes","serviceFulfilment","paymentTermProfiles","invoiceCreditNotes","sessions","sessionPasses","salesOrders","useCatalogue","sessionNotices","sessionAppointments","oneTimeCustomers","sessionRequests","sessionRoomReservations","sessionRoomHire"],"needs":[]}]},{"process":"payments","levels":[{"level":"off","features":[],"needs":[]},{"level":"online","features":["onlinePayments"],"needs":[{"process":"money","level":"statements"}]}]},{"process":"tax","levels":[{"level":"none","features":[],"needs":[]},{"level":"vat","features":["vatManagement","vatDeclarations","vatGroups","vatRateHistory","vatCounterparty","vatReport","supplyClassification","viesVerification","recapitulativeStatement","inputVat","salesTax","vatFilingProfiles"],"needs":[{"process":"money","level":"invoices"}]},{"level":"books","features":["einvoiceCustomerDelivery","accountingBook","accountingPeriods","accountingConnectors","bankImport","mtdSubmission","accountingExportProfiles"],"needs":[{"process":"money","level":"invoices"}]}]},{"process":"purchases","levels":[{"level":"none","features":[],"needs":[]},{"level":"expenses","features":["supplyExpenses","expenseRepartitionWizard","scheduledExpenses","expenseRepartition","expenseCategories","supplierContacts"],"needs":[{"process":"money","level":"invoices"}]},{"level":"full","features":["purchases","premisesLease","assetRegister","purchaseAnalytics","foreignCurrencyPurchases","purchaseOrders","stockManagement","stockLots","stockReceiving","stockTakeOut","stockReorder","stockReturns","stockCounts","stockCycleCounts","stockItemGroups","stockTags","stockScanning","counterReceipts","counterTillSessions","stockTagReads","stockExpiryReport","stockHandlingUnits","counterOfflineCash","unitsOfMeasure","counterTillLayout","counterReceiptPrinter","counterEmbeddedTerminal","counterCashReasons","stockLabels","counterStockOnKeys","tillCategories","stockCountReasons","counterTagSales","goodsDelivery","counterTseDe","counterIscaFr"],"needs":[{"process":"money","level":"invoices"}]}]},{"process":"presentation","levels":[{"level":"basic","features":["uniqueMonograms"],"needs":[]},{"level":"branded","features":["workspaceVocabulary","workspaceBranding"],"needs":[]},{"level":"public","features":["publicListings","spaceInquiries"],"needs":[]}]},{"process":"operations","levels":[{"level":"basic","features":["pdfExport","dataExport","documents","formHelpHints","uiAnimations","regionalFormats","memberDataExport","navigationStyle","demoMode","memberAccountMenu","memberGettingStarted","setupGuide","dataReport","quickSearch","organisation","privacyRecords","businessesSummary"],"needs":[]},{"level":"insight","features":["decisionSurface","biReportDesigner","workspaceOverview","mainActivitiesOrder"],"needs":[]},{"level":"advanced","features":["multiSite","environmentPairs","deployments","configurationTransfer","instanceWizard","memberEnvironments","workspaceLibrary","configurableSettings","performanceTraces"],"needs":[]}]},{"process":"assistant","levels":[{"level":"off","features":[],"needs":[]},{"level":"on","features":["recordingPrivacy","mcpAccess","taskRecorder","webMcp"],"needs":[]}]}],"catalogue_version":2,"additions":[{"addition":"door_tablet","process":"bookings","needs":"simple","or_feature":"sessions","features":["kioskMode","nfcBadges","qrBadges","kioskMemberPhotos","badgeSignIn","kioskEnrolment"]},{"addition":"payment_reminders","process":"money","needs":"invoices","features":["dunning","paymentReminders","reminderEmail"]},{"addition":"carnets","process":"money","needs":"invoices","features":["carnets"]},{"addition":"guest_passes","process":"money","needs":"invoices","features":["guestPasses"]},{"addition":"report_design","process":"money","needs":"invoices","features":["reportDesignExchange","reportLayouts","reportTexts","letterStandard","reportDesigner"]},{"addition":"stock","process":"purchases","needs":"expenses","features":["stockManagement","stockLots","stockReceiving","stockTakeOut","stockReorder","stockReturns","stockCounts","stockCycleCounts","stockItemGroups","stockTags","stockScanning","stockTagReads","stockExpiryReport","stockHandlingUnits","stockLabels","stockCountReasons","goodsDelivery"]}],"presets":[{"preset":"essentiel","levels":[{"process":"bookings","level":"simple"},{"process":"community","level":"basic"},{"process":"money","level":"statements"},{"process":"payments","level":"off"},{"process":"tax","level":"none"},{"process":"purchases","level":"none"},{"process":"presentation","level":"basic"},{"process":"operations","level":"basic"},{"process":"assistant","level":"off"}],"additions":[]},{"preset":"standard","levels":[{"process":"bookings","level":"resources"},{"process":"community","level":"organised"},{"process":"money","level":"invoices"},{"process":"payments","level":"off"},{"process":"tax","level":"none"},{"process":"purchases","level":"expenses"},{"process":"presentation","level":"branded"},{"process":"operations","level":"insight"},{"process":"assistant","level":"off"}],"additions":["payment_reminders","carnets","guest_passes","report_design"]},{"preset":"complet","levels":[{"process":"bookings","level":"measured"},{"process":"community","level":"organised"},{"process":"money","level":"invoices"},{"process":"payments","level":"online"},{"process":"tax","level":"books"},{"process":"purchases","level":"full"},{"process":"presentation","level":"public"},{"process":"operations","level":"advanced"},{"process":"assistant","level":"off"}],"additions":["door_tablet","payment_reminders","carnets","guest_passes","report_design","stock"]}]}$json$::jsonb;
$fn$;
revoke execute on function public.setup_level_catalogue() from public, anon, authenticated;

-- ── the profiles ──
-- Every kind whole, so that one place says what a kind switches on. The Demo and the app's list of till countries are
-- written from this block and from counter_country_operations.
-- BEGIN BUSINESS KIND PROFILES (read by dart run tool/build_business_kinds.dart)
update public.business_kinds k set feature_profile = v.profile
  from (values
  ('coworking', '{"placeBooking": true, "moneyTab": true, "services": true, "invoicing": true, "workspaceOverview": true, "workspaceStatus": true, "standaloneInvoicing": true, "billingCustomers": true, "invoiceCreditNotes": true, "serviceCategories": true, "vatManagement": true, "supplyExpenses": true, "purchases": true, "configurableSettings": true}'::jsonb),
  ('studio', '{"placeBooking": false, "moneyTab": true, "services": true, "invoicing": true, "workspaceOverview": true, "workspaceStatus": true, "standaloneInvoicing": true, "billingCustomers": true, "invoiceCreditNotes": true, "serviceCategories": true, "vatManagement": true, "supplyExpenses": true, "purchases": true, "configurableSettings": true, "onlinePayments": true, "messagesHub": true, "publicListings": true, "sessions": true, "sessionPasses": true, "sessionAppointments": true, "sessionNotices": true, "sessionRequests": true, "sessionRoomReservations": true}'::jsonb),
  ('practice', '{"placeBooking": false, "moneyTab": true, "services": true, "invoicing": true, "workspaceOverview": true, "workspaceStatus": true, "standaloneInvoicing": true, "billingCustomers": true, "invoiceCreditNotes": true, "serviceCategories": true, "vatManagement": true, "supplyExpenses": true, "purchases": true, "configurableSettings": true, "onlinePayments": true, "messagesHub": true, "publicListings": true, "sessions": true, "sessionPasses": true, "sessionAppointments": true, "sessionNotices": true}'::jsonb),
  ('salon', '{"placeBooking": false, "moneyTab": true, "services": true, "invoicing": true, "workspaceOverview": true, "workspaceStatus": true, "standaloneInvoicing": true, "billingCustomers": true, "invoiceCreditNotes": true, "serviceCategories": true, "vatManagement": true, "supplyExpenses": true, "purchases": true, "configurableSettings": true, "onlinePayments": true, "messagesHub": true, "publicListings": true, "sessions": true, "sessionPasses": true, "sessionAppointments": true, "sessionNotices": true}'::jsonb),
  ('freelancer', '{"placeBooking": false, "moneyTab": true, "services": true, "invoicing": true, "workspaceOverview": true, "workspaceStatus": true, "standaloneInvoicing": true, "billingCustomers": true, "invoiceCreditNotes": true, "serviceCategories": true, "vatManagement": true, "supplyExpenses": true, "purchases": true, "configurableSettings": true, "customerQuotes": true, "serviceFulfilment": true}'::jsonb),
  ('shop', '{"placeBooking": false, "moneyTab": true, "services": true, "invoicing": true, "workspaceOverview": true, "workspaceStatus": true, "standaloneInvoicing": true, "billingCustomers": true, "invoiceCreditNotes": true, "serviceCategories": true, "vatManagement": true, "supplyExpenses": true, "purchases": true, "configurableSettings": true, "purchaseOrders": true, "stockManagement": true, "stockReceiving": true, "stockTakeOut": true, "stockLots": true, "stockReorder": true, "stockItemGroups": true, "stockScanning": true, "stockCounts": true, "counterReceipts": true, "counterTillSessions": true}'::jsonb),
  ('service', '{"placeBooking": false, "moneyTab": true, "services": true, "invoicing": true, "workspaceOverview": true, "workspaceStatus": true, "standaloneInvoicing": true, "billingCustomers": true, "invoiceCreditNotes": true, "serviceCategories": true, "vatManagement": true, "supplyExpenses": true, "purchases": true, "configurableSettings": true, "onlinePayments": true, "messagesHub": true, "publicListings": true, "customerQuotes": true, "serviceFulfilment": true}'::jsonb)
  ) v (code, profile)
 where k.code = v.code;
-- END BUSINESS KIND PROFILES

-- ── a till only where the country has one ──
-- Whether a shop of [p_country] can sell at a till: a receipt is supported there under at least one declared case, through
-- an adapter this installation has. A country that is not known restricts nothing, as with every feature.
create function public.country_has_till(p_country text)
returns boolean language sql stable security definer set search_path = public as $fn$
  select btrim(coalesce(p_country, '')) = '' or exists (
    select 1 from public.counter_country_operations o
     where o.country_code = upper(btrim(p_country)) and o.operation = 'issue_receipt' and o.outcome = 'supported'
       and o.adapter = any (public.counter_adapters()))
$fn$;
revoke execute on function public.country_has_till(text) from public, anon, authenticated;

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text
language plpgsql
as $f$
begin
  if position(p_old in p_def) = 0 then
    return null;
  end if;
  return replace(p_def, p_old, p_new);
end
$f$;

do $patch$
declare
  v_def text := pg_get_functiondef('public.apply_business_kind_v1(uuid, uuid, text, text, integer, text, jsonb, jsonb)'::regprocedure);
  v_new text;
begin
  v_new := pg_temp.anchor_replace(v_def, $a$  v_moved text[];
begin$a$, $b$  v_moved text[];
  v_left_off text[] := '{}';
begin$b$);
  v_new := pg_temp.anchor_replace(v_new, $a$  v_before := public.setting_value(p_workspace, 'business.kind') #>> '{}';$a$,
$b$  -- a till the country has no rules for is part of the proposal and stays off
  if not public.country_has_till((select w.country_code from public.workspaces w where w.id = p_workspace)) then
    select coalesce(array_agg(e.key order by e.key), '{}'::text[]) into v_left_off
      from jsonb_each(coalesce(p_flags, '{}'::jsonb)) e
     where e.key in ('counterReceipts', 'counterTillSessions') and e.value = 'true'::jsonb;
    p_flags := p_flags - v_left_off;
  end if;
  v_before := public.setting_value(p_workspace, 'business.kind') #>> '{}';$b$);
  v_new := pg_temp.anchor_replace(v_new, $a$    'kind_stage', v_kind_outcome, 'flags_stage', v_flags_outcome);$a$,
$b$    'kind_stage', v_kind_outcome, 'flags_stage', v_flags_outcome, 'left_off', to_jsonb(v_left_off));$b$);
  if v_new is null then
    raise exception 'apply_business_kind_v1 is not the function this patch was written for' using errcode = 'P0001';
  end if;
  execute v_new;
end
$patch$;

-- ── who manages the suppliers ──
-- restates 0458
create or replace function public.supplier_guard(p_workspace_id uuid)
returns uuid language plpgsql security definer set search_path = public as $fn$
declare
  v_member uuid;
begin
  if auth.uid() is null or not (public.has_permission(p_workspace_id, 'manageBilling')
                                         or public.has_permission(p_workspace_id, 'managePurchases')) then
    raise exception 'not allowed to manage suppliers' using errcode = 'DKN01';
  end if;
  -- whoever orders needs the suppliers as whoever records an expense does
  if not (public.feature_effective(p_workspace_id, 'supplyExpenses') or public.feature_effective(p_workspace_id, 'purchases')) then
    raise exception 'supplier management is switched off in this space' using errcode = 'DKN01';
  end if;
  select id into v_member from public.members
   where workspace_id = p_workspace_id and user_id = auth.uid() and status = 'active';
  return v_member;
end;
$fn$;
revoke execute on function public.supplier_guard(uuid) from public, anon, authenticated;

notify pgrst, 'reload schema';
select public.set_deskilo_schema_version(1325);
