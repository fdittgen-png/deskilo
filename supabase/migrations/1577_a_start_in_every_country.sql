-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
--
-- A business starts from a configuration in every country, and no configuration changes its place in VAT or its language.
--
--   * A configuration that works out the public holidays is used without them where the app knows none for the country of
--     the business. They are named (`closure_days`, `holidays`) in the answer and, before it, in the preview.
--   * The French template for associations no longer states a language or a place in VAT: both are asked when a business is
--     made. It states its region instead, so its fees in euros stay out, named, of a business in another currency.
--   * A configuration that is merged leaves the confirmed place in VAT and the chosen language of a business as they are,
--     and names what it left out (`identity`, `kept_here`). A deployment and the making of a business are as before.
--   * The closing days of another country stay out and are named (`holidays_elsewhere`). The holidays that were worked out
--     for the country of this very business stay.
--   * A business without places starts with one fee of nothing also when its configuration brought no fee.

-- the text p_def with p_old replaced by p_new; null unless p_old stands in it exactly once
create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text) returns text language sql as $fn$
  select case when (length(p_def) - length(replace(p_def, p_old, ''))) = length(p_old) then replace(p_def, p_old, p_new) end
$fn$;
-- a function written again with each pair of p_changes (old, new) replaced once
create or replace function pg_temp.change_in(p_function regprocedure, p_changes text[]) returns void language plpgsql as $fn$
declare v_def text := pg_get_functiondef(p_function); i int;
begin
  for i in 1 .. array_length(p_changes, 1) loop
    v_def := pg_temp.anchor_replace(v_def, p_changes[i][1], p_changes[i][2]);
    if v_def is null then raise exception '% is not the function this was written for (change %)', p_function, i using errcode = 'P0001'; end if;
  end loop;
  execute v_def;
end;
$fn$;

-- ── what a merged configuration leaves as it is ──
-- Whether [p_key] of the configuration [p_ws] stays out of a business that said it itself: its confirmed place in VAT, with the
-- reason for an exemption that belongs to it, and its language. A language the app does not know is left to the store, which
-- refuses it.
create or replace function public.configuration_identity_kept(p_workspace_id uuid, p_ws jsonb, p_key text)
returns boolean
language sql
stable
security definer
set search_path to 'public'
as $$
  select coalesce((select case
      when not p_ws ? p_key then false
      when p_key = 'vat_regime' then w.vat_regime_confirmed_at is not null and p_ws ->> p_key is distinct from w.vat_regime
      when p_key = 'tax_exemption_reason' then p_ws ? 'vat_regime' and w.vat_regime_confirmed_at is not null
        and p_ws ->> 'vat_regime' is distinct from w.vat_regime
      when p_key = 'default_locale' then coalesce(w.default_locale, '') <> '' and p_ws ->> p_key is distinct from w.default_locale
        and (coalesce(p_ws ->> p_key, '') = '' or public.document_language_supported(p_ws ->> p_key))
      else false end
    from public.workspaces w where w.id = p_workspace_id), false)
$$;
revoke execute on function public.configuration_identity_kept(uuid, jsonb, text) from public, anon, authenticated;
comment on function public.configuration_identity_kept(uuid, jsonb, text) is
  'Whether a merged configuration leaves this key of the business as it is: the confirmed place in VAT with its exemption reason, and the chosen language.';

-- ── the holidays ──
select pg_temp.change_in('public.template_snapshot(public.workspace_templates, uuid)', array[
  [$o$  v_days jsonb;
begin$o$, $n$  v_days jsonb;
  v_refused jsonb := '[]'::jsonb;
begin$n$],
  [$o$    select coalesce(jsonb_agg(jsonb_build_object('day', h.day, 'reason', h.key) order by h.day), '[]'::jsonb)
      into v_days
      from generate_series(v_year, v_year + v_years - 1) y
     cross join lateral public.public_holidays(coalesce(v_country, ''), y) h
     where not exists (select 1 from public.invoices i
                        where i.workspace_id = p_workspace_id
                          and i.period = to_char(h.day, 'YYYY-MM'));
$o$, $n$    begin
      select coalesce(jsonb_agg(jsonb_build_object('day', h.day, 'reason', h.key) order by h.day), '[]'::jsonb)
        into v_days
        from generate_series(v_year, v_year + v_years - 1) y
       cross join lateral public.public_holidays(coalesce(v_country, ''), y) h
       where not exists (select 1 from public.invoices i
                          where i.workspace_id = p_workspace_id
                            and i.period = to_char(h.day, 'YYYY-MM'));
    exception when invalid_parameter_value then
      -- the app knows no holidays of this country: the rest is used, and what is missing is named
      v_days := '[]'::jsonb;
      v_refused := jsonb_build_array(jsonb_build_object('entity', 'closure_days', 'code', 'holidays', 'target', upper(coalesce(v_country, '')),
        'reason', format('the app has no public holidays for %s', upper(coalesce(v_country, '')))));
    end;
$n$],
  [$o$    'tables', v_tables);
end;$o$, $n$    'tables', v_tables,
    -- the days worked out for this very business, so that they are not taken for those of another country
    'holidays_here', coalesce((select jsonb_agg(e.value -> 'day') from jsonb_array_elements(v_days) e), '[]'::jsonb),
    'refused', v_refused);
end;$n$]]);

select pg_temp.change_in('public.configuration_source_fence(uuid, jsonb)', array[
  [$o$  v_present boolean;
begin$o$, $n$  v_present boolean;
  v_here jsonb;
begin$n$],
  [$o$  -- a validation threshold is an amount: in another currency each policy$o$, $n$  -- a day on which another country is closed is none here; the holidays worked out for this business are
  if v_src_country is not null and v_src_country is distinct from v_country and jsonb_typeof(v_t->'closure_days') = 'array' then
    select coalesce(jsonb_agg(e.value order by e.ordinality), '[]'::jsonb) into v_here
      from jsonb_array_elements(v_t->'closure_days') with ordinality e
     where case when jsonb_typeof(p_configuration->'holidays_here') = 'array' then p_configuration->'holidays_here' else '[]'::jsonb end ? (e.value->>'day');
    if jsonb_array_length(v_here) < jsonb_array_length(v_t->'closure_days') then
      v_refused := v_refused || jsonb_build_array(jsonb_build_object('entity', 'closure_days', 'code', 'holidays_elsewhere',
        'source', v_src_country, 'target', v_country,
        'reason', format('the configuration''s closing days are those of %s and this business is in %s', v_src_country, v_country)));
      v_t := case when v_here = '[]'::jsonb then v_t - 'closure_days' else v_t || jsonb_build_object('closure_days', v_here) end;
    end if;
  end if;

  -- a validation threshold is an amount: in another currency each policy$n$]]);

-- ── the preview, the apply and the import ──
select pg_temp.change_in('public.configuration_change_set(uuid, jsonb, text[], text)', array[
  [$o$      if v_k = 'lexicon' then
        v_after$o$, $n$      -- and so do its place in VAT and its language
      if p_mode = 'merge' and public.configuration_identity_kept(p_to, v_src_ws, v_k) then
        if v_k <> 'tax_exemption_reason' and coalesce(v_after #>> '{}', '') <> '' then
          v_items := v_items || jsonb_build_object('scope', 'workspace', 'op', 'change', 'key', v_k,
            'before', v_dst->'workspace'->v_k, 'after', v_dst->'workspace'->v_k, 'attention', true, 'reason', 'kept_here');
        end if;
        continue;
      end if;
      if v_k = 'lexicon' then
        v_after$n$]]);

select pg_temp.change_in('public.preview_workspace_template(uuid, uuid, text[])', array[
  [$o$  v_head jsonb;
begin$o$, $n$  v_head jsonb;
  v_snapshot jsonb;
begin$n$],
  [$o$    return v_head || jsonb_build_object('groups', '[]'::jsonb);
  end if;
  return v_head || jsonb_build_object('groups',$o$, $n$    return v_head || jsonb_build_object('groups', '[]'::jsonb, 'refused', '[]'::jsonb);
  end if;
  v_snapshot := public.template_snapshot(v_tpl, p_workspace_id);
  return v_head || jsonb_build_object('refused', case when v_compat->'selected' ? 'closure_days' then v_snapshot->'refused' else '[]'::jsonb end,
    'groups',$n$],
  [$o$p_workspace_id, public.template_snapshot(v_tpl, p_workspace_id),$o$, $n$p_workspace_id, v_snapshot,$n$]]);

select pg_temp.change_in('public.apply_workspace_template(uuid, uuid, text[])', array[
  [$o$           from public.workspaces o where o.id = v_tpl.owner_workspace_id), '{}'::jsonb),
        'tables', v_tables,$o$, $n$           from public.workspaces o where o.id = v_tpl.owner_workspace_id),
        -- one that belongs to nobody says in which region it is right
        case when v_tpl.owner_workspace_id is null then jsonb_strip_nulls(jsonb_build_object(
          'currency_code', v_tpl.regional->>'currency_code', 'country_code', v_tpl.regional->>'country_code')) end, '{}'::jsonb),
        'tables', v_tables, 'holidays_here', v_snapshot->'holidays_here',$n$],
  [$o$                               'refused', coalesce(v_imported->'refused', '[]'::jsonb),$o$,
   $n$                               'refused', case when 'closure_days' = any (v_selected) then v_snapshot->'refused' else '[]'::jsonb end
                                 || coalesce(v_imported->'refused', '[]'::jsonb),$n$]]);

select pg_temp.change_in('public.import_workspace_configuration(uuid, jsonb, text)', array[
  [$o$    raise exception 'malformed configuration' using errcode = 'DKN02', detail = 'configuration';
  end if;

  -- VAT rates first$o$, $n$    raise exception 'malformed configuration' using errcode = 'DKN02', detail = 'configuration';
  end if;
  -- what this business said itself stays when a configuration is merged into it
  if p_mode = 'merge' then
    for v_row in select to_jsonb(k) from unnest(array['tax_exemption_reason', 'vat_regime', 'default_locale']) k
                  where public.configuration_identity_kept(p_workspace_id, v_ws, k) loop
      if v_row #>> '{}' <> 'tax_exemption_reason' and coalesce(v_ws->>(v_row #>> '{}'), '') <> '' then
        v_fence := jsonb_set(v_fence, '{refused}', (v_fence->'refused') || jsonb_build_object('entity', 'identity', 'code', 'kept_here',
          'field', v_row #>> '{}', 'reason', 'this business said it itself, and keeps it'));
      end if;
      v_ws := v_ws - (v_row #>> '{}');
    end loop;
  end if;

  -- VAT rates first$n$]]);

-- ── the fees of a business without places ──
select pg_temp.change_in('public.create_business_v1(uuid, text, text, text, text, text, boolean, uuid, jsonb, jsonb, jsonb, jsonb)', array[
  [$o$    -- the owner says how much; a template brings its own. Written here because the money of the business may be off.
    if p_template_id is null and not public.feature_effective(v_ws, 'placeBooking') then$o$,
   $n$    -- the owner says how much, unless a template brought its own: one that holds none, or whose fees are in another
    -- currency, did not. Written here because the money of the business may be off.
    if not public.feature_effective(v_ws, 'placeBooking') and not exists (
         select 1 from public.workspace_templates t join public.workspace_template_applications a on a.template_id = t.id and a.workspace_id = v_ws
          where t.id = p_template_id and 'tariffs' = any (a.entities)
            and jsonb_array_length(coalesce(t.configuration->'tables'->'fee_bands', '[]'::jsonb)) > 0
            and not a.result->'refused' @> '[{"entity": "tariffs", "code": "currency"}]'::jsonb) then$n$]]);

-- ── the template for associations ──
-- written by dart run tool/build_builtin_templates.dart --sql association_fr
select public.rest_lets_migration();
insert into public.workspace_templates (key, name, description, sort_order, visibility, schema_version, tags, kinds, entities, floor_plan, configuration, words, regional)
values ('association_fr', 'Association de coworking (France)', 'Pour une association de coworking en France : demi-journées de 7 h à 13 h et de 13 h à 19 h du lundi au vendredi, jours fériés de l''année et de la suivante, cotisations à 50 % et 100 %, deux carnets prépayés pour qui ne cotise pas, les rôles du bureau, un calendrier où se prennent les validations, les mots de l''association, et deux étages prêts à réserver.', 1, 'builtin', 1, '{association,coworking,france}', '{association,coworking}', '{tariffs,credit_products,floor_plan,booking_rules,closure_days,lexicon,workspace_roles,features}',
  $tpl$[{"name":"Rez-de-chaussée","sort_order":0,"bookable_as_whole":false,"price_cents":0,"background_path":"","site":null,"images":[],"offices":[{"name":"Salle principale","color":0,"bookable_as_whole":true,"price_cents":0,"x":0,"y":0,"w":40,"h":24,"desks":[{"name":"Table 1","x":2,"y":2,"w":14,"h":8,"bookable_as_whole":true,"price_cents":0,"seats":[{"name":"A1","x":3,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]},{"name":"A2","x":9,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]}]},{"name":"Table 2","x":22,"y":2,"w":14,"h":8,"bookable_as_whole":true,"price_cents":0,"seats":[{"name":"B1","x":23,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]},{"name":"B2","x":29,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]}]}]}]},{"name":"Étage","sort_order":1,"bookable_as_whole":false,"price_cents":0,"background_path":"","site":null,"images":[],"offices":[{"name":"Salle du haut","color":0,"bookable_as_whole":true,"price_cents":0,"x":0,"y":0,"w":40,"h":24,"desks":[{"name":"Table 3","x":2,"y":2,"w":14,"h":8,"bookable_as_whole":true,"price_cents":0,"seats":[{"name":"C1","x":3,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]},{"name":"C2","x":9,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]}]},{"name":"Table 4","x":22,"y":2,"w":14,"h":8,"bookable_as_whole":true,"price_cents":0,"seats":[{"name":"D1","x":23,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]},{"name":"D2","x":29,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]}]}]}]}]$tpl$::jsonb,
  $cfg${"workspace":{"booking_rules":{"granularity":"half_day","open_weekdays":[1,2,3,4,5],"work_start_minutes":420,"half_boundary_minutes":780,"work_end_minutes":1140,"max_series_days":180,"advance_horizon_days":90,"max_duration_minutes":1440,"min_duration_minutes":30},"subscription_levels":{"allow_custom":false,"extra_levels":[],"enabled_presets":[50,100]},"feature_flags":{"accessorySupplements":false,"accountingBook":false,"accountingConnectors":false,"accountingExportProfiles":false,"accountingPeriods":false,"adminInvoicing":false,"adminLevelAssign":false,"adminSeatBlocking":false,"assetRegister":false,"autoCheckInOut":false,"availabilitySearch":false,"badgeSignIn":false,"bankImport":false,"biReportDesigner":false,"billingCustomers":false,"bookForOthers":true,"bookingGate":true,"bookingPolicies":true,"businessesOnOtherServers":false,"businessesSummary":true,"calendarFileExport":true,"calendarHub":true,"calendarTab":true,"calendarValidations":true,"calendarViews":true,"capacityKpi":false,"captureProtection":true,"carnets":true,"clientRecords":false,"coOwner":false,"configurableSettings":false,"configurationTransfer":false,"counterCashReasons":false,"counterEmbeddedTerminal":false,"counterIscaFr":false,"counterOfflineCash":false,"counterReceiptPrinter":false,"counterReceipts":false,"counterStockOnKeys":false,"counterTagSales":false,"counterTillLayout":false,"counterTillSessions":false,"counterTseDe":false,"customFields":false,"customRoles":true,"customerItemCodes":false,"customerQuotes":false,"dataAccessLog":false,"dataExport":true,"dataReport":true,"dataTakeOn":true,"decisionSurface":false,"deletionRequests":true,"deliveryCharges":false,"demoMode":false,"deployments":false,"documents":true,"dunning":false,"einvoiceCustomerDelivery":false,"employees":false,"environmentPairs":false,"eventsTab":false,"expenseCategories":false,"expenseRepartition":false,"expenseRepartitionWizard":false,"externalRooms":false,"financeFaces":true,"foreignCurrencyPurchases":false,"formHelpHints":true,"goodsDelivery":false,"guestParticipation":false,"guestPasses":false,"holidayImport":false,"inputVat":false,"instanceWizard":false,"interWorkspaceOrders":false,"invoiceAddressWindow":false,"invoiceCreditNotes":false,"invoiceEmail":false,"invoiceJourney":false,"invoicePdfTemplate":false,"invoiceSettlement":false,"invoicing":true,"invoicingWizard":false,"kioskEnrolment":false,"kioskMemberPhotos":false,"kioskMode":false,"letterStandard":false,"levelBooking":false,"mainActivitiesOrder":false,"managedProfileAccess":false,"managedProfiles":false,"mcpAccess":false,"meetingRooms":false,"memberAbsences":false,"memberAccountMenu":false,"memberDataExport":true,"memberEnvironments":false,"memberGettingStarted":true,"memberNotifications":true,"memberOrigin":false,"memberPage":false,"memberPaymentTerms":false,"memberReports":false,"membersDirectory":false,"messageForwarding":true,"messageGestures":true,"messageMentions":true,"messagesHub":true,"moneyTab":true,"mtdSubmission":false,"multiSite":false,"navigationStyle":true,"nfcBadges":false,"nfcSeatTags":false,"notificationGrouping":false,"numberSequences":false,"oneTimeCustomers":false,"onlinePayments":false,"organisation":true,"parking":false,"paymentReminders":false,"paymentTermProfiles":false,"pdfExport":true,"performanceTraces":false,"personalInfo":true,"personalShell":false,"placeBooking":true,"placeFeedback":true,"planDecor":true,"planMemberPhotos":false,"planObjectDelete":true,"premisesLease":false,"priceNegotiations":false,"privacyRecords":false,"projectMilestones":false,"projectSchedule":false,"projectTime":false,"promotions":false,"publicHolidays":false,"publicListings":false,"purchaseAnalytics":false,"purchaseOrders":false,"purchases":false,"pushNotifications":true,"qrBadges":false,"quickSearch":true,"recapitulativeStatement":false,"recordingPrivacy":false,"regionalFormats":true,"reminderEmail":false,"reportDesignExchange":false,"reportDesigner":false,"reportLayouts":false,"reportTexts":false,"richMessageRefs":true,"roleAssignment":true,"roleManagement":true,"salesOrders":false,"salesTax":false,"scheduledExpenses":false,"seatDayTimeline":true,"seriesBooking":true,"serviceCategories":false,"serviceFulfilment":false,"services":true,"sessionAppointments":false,"sessionFreelanceFees":false,"sessionNotices":false,"sessionPasses":false,"sessionRequests":false,"sessionRoomHire":false,"sessionRoomReservations":false,"sessions":false,"settlementFold":false,"setupGuide":true,"singleRoomLevelNames":true,"spaceInquiries":true,"spaceQrCodes":true,"spaceRental":false,"standaloneInvoicing":false,"stockCountReasons":false,"stockCounts":false,"stockCycleCounts":false,"stockExpiryReport":false,"stockHandlingUnits":false,"stockItemGroups":false,"stockLabels":false,"stockLots":false,"stockManagement":false,"stockReceiving":false,"stockRecipes":false,"stockReorder":false,"stockReturns":false,"stockScanning":false,"stockTagReads":false,"stockTags":false,"stockTakeOut":false,"subscriptionInvoices":false,"supplierContacts":false,"supplyClassification":false,"supplyExpenses":false,"systemDate":false,"taskRecorder":false,"tillCategories":false,"uiAnimations":true,"uniqueMonograms":true,"unitsOfMeasure":false,"usageInvoices":false,"usageRecords":false,"usageReport":false,"useCatalogue":false,"validationChain":false,"validationScopes":false,"vatCounterparty":false,"vatDeclarations":false,"vatFilingProfiles":false,"vatGroups":false,"vatManagement":false,"vatRateHistory":false,"vatReport":false,"viesVerification":false,"webMcp":false,"whatsappIntegration":false,"workingHours":true,"workspaceBranding":false,"workspaceLibrary":false,"workspaceOverview":false,"workspaceStatus":false,"workspaceVocabulary":true},"lexicon":{"fr":{"spaceKindSeat":"Place","spaceKindLevel":"Étage","shellReserveButton":"Réservations"}}},"tables":{"fee_bands":[{"from_pct":0,"to_pct":50,"fee_cents":5000,"overage_fee_cents":0},{"from_pct":50,"to_pct":100,"fee_cents":10000,"overage_fee_cents":0}],"workspace_roles":[{"key":"tresorier","names":{"fr":"Trésorier·ère","en":"Treasurer","de":"Kassenwart","es":"Tesorero/a","it":"Tesoriere"},"permissions":["viewFinances","issueInvoices","manageBilling","approveExpenses","exportData"],"sort_order":1,"active":true},{"key":"secretaire","names":{"fr":"Secrétaire","en":"Secretary","de":"Schriftführer","es":"Secretario/a","it":"Segretario"},"permissions":["manageMembers","manageDocuments","viewPersonalData"],"sort_order":2,"active":true},{"key":"referent_salle","names":{"fr":"Référent·e de salle","en":"Room steward","de":"Raumverantwortlicher","es":"Responsable de sala","it":"Referente di sala"},"permissions":["manageReservations","manageValidation","operateKiosk"],"sort_order":3,"active":true}],"credit_products":[{"name":"Carnet 10 demi-journées","half_days":10,"price_cents":5000,"validity_months":null,"active":true,"sort_order":1},{"name":"Carnet 20 demi-journées","half_days":20,"price_cents":8000,"validity_months":null,"active":true,"sort_order":2}]},"holidays":{"years":2}}$cfg$::jsonb,
  $words${}$words$::jsonb,
  $reg${"country_code":"FR","currency_code":"EUR","timezone":"Europe/Paris","locale":"fr"}$reg$::jsonb)
on conflict (key) where owner_workspace_id is null do update set name = excluded.name, description = excluded.description, sort_order = excluded.sort_order, visibility = excluded.visibility, schema_version = excluded.schema_version, tags = excluded.tags, kinds = excluded.kinds, entities = excluded.entities, floor_plan = excluded.floor_plan, configuration = excluded.configuration, words = excluded.words, regional = excluded.regional;
select public.rest_lets_nobody();

select public.set_deskilo_schema_version(1577);
