-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (two functions restated; nothing stored changes, and nothing that is on goes off. An app of the last release plans
-- with its own table and writes the features it names, as before)
--
-- A level brings what its name says, and the rest are additions, for the assistant as in the app.
--
--   * setup_level_catalogue: a level lists its own features only. Classes, teachers' rooms, memberships on invoices,
--     quotes, orders, projects, the till, the lease, several addresses, client records and staff stand beside the
--     levels as additions with a switch of their own. The purchases levels need money at statements. Catalogue version 3.
--   * setup_levels_plan: a preset switches on the additions it names, and leaves bookings at none and the additions for
--     places out in a business that books no places. What the caller names wins over the preset. An addition whose
--     feature needs another feature that stays off is a gap naming it. A gap the business already has blocks nothing.
-- Refusals: as before (DKS02 for an unknown workspace, preset or level).

-- restates 1360
create or replace function public.setup_level_catalogue()
returns jsonb language sql immutable set search_path = public as $fn$
  select $json${"processes":[{"process":"bookings","levels":[{"level":"none","features":[],"needs":[]},{"level":"simple","features":["seriesBooking","bookForOthers","spaceQrCodes","workingHours","planObjectDelete","bookingPolicies","seatDayTimeline","bookingGate","singleRoomLevelNames","calendarFileExport","placeFeedback","planDecor","placeBooking"],"needs":[]},{"level":"resources","features":["adminSeatBlocking","levelBooking","adminLevelAssign","planMemberPhotos","publicHolidays","holidayImport","guestParticipation","meetingRooms","parking","externalRooms","spaceRental"],"needs":[]},{"level":"measured","features":["autoCheckInOut","nfcSeatTags","capacityKpi"],"needs":[]}]},{"process":"community","levels":[{"level":"basic","features":["calendarTab","eventsTab","pushNotifications","membersDirectory","memberNotifications","deletionRequests","roleManagement","notificationGrouping","calendarHub","richMessageRefs","personalInfo","messageGestures","calendarViews","messagesHub","memberPage","messageForwarding","captureProtection","roleAssignment","messageMentions"],"needs":[]},{"level":"organised","features":["whatsappIntegration","coOwner","validationScopes","validationChain","calendarValidations","managedProfiles","managedProfileAccess","memberOrigin","customRoles","customFields"],"needs":[]}]},{"process":"money","levels":[{"level":"none","features":[],"needs":[]},{"level":"statements","features":["moneyTab","services","accessorySupplements","memberReports","dataAccessLog","financeFaces","priceNegotiations","serviceCategories","promotions"],"needs":[]},{"level":"invoices","features":["invoicing","adminInvoicing","invoicePdfTemplate","invoiceAddressWindow","numberSequences","workspaceStatus","invoiceSettlement","invoiceJourney","invoicingWizard","invoiceEmail","standaloneInvoicing","billingCustomers","paymentTermProfiles","invoiceCreditNotes"],"needs":[]}]},{"process":"payments","levels":[{"level":"off","features":[],"needs":[]},{"level":"online","features":["onlinePayments"],"needs":[{"process":"money","level":"statements"}]}]},{"process":"tax","levels":[{"level":"none","features":[],"needs":[]},{"level":"vat","features":["vatManagement","vatDeclarations","vatGroups","vatRateHistory","vatCounterparty","vatReport","supplyClassification","viesVerification","recapitulativeStatement","inputVat","salesTax","vatFilingProfiles"],"needs":[{"process":"money","level":"invoices"}]},{"level":"books","features":["einvoiceCustomerDelivery","accountingBook","accountingPeriods","accountingConnectors","bankImport","mtdSubmission","accountingExportProfiles"],"needs":[{"process":"money","level":"invoices"}]}]},{"process":"purchases","levels":[{"level":"none","features":[],"needs":[]},{"level":"expenses","features":["supplyExpenses","scheduledExpenses","expenseCategories","supplierContacts"],"needs":[{"process":"money","level":"statements"}]},{"level":"full","features":["purchases","purchaseAnalytics","foreignCurrencyPurchases","purchaseOrders","unitsOfMeasure"],"needs":[{"process":"money","level":"statements"}]}]},{"process":"presentation","levels":[{"level":"basic","features":["uniqueMonograms"],"needs":[]},{"level":"branded","features":["workspaceVocabulary","workspaceBranding"],"needs":[]},{"level":"public","features":["publicListings","spaceInquiries"],"needs":[]}]},{"process":"operations","levels":[{"level":"basic","features":["pdfExport","dataExport","documents","formHelpHints","uiAnimations","regionalFormats","memberDataExport","navigationStyle","demoMode","memberAccountMenu","memberGettingStarted","setupGuide","dataReport","quickSearch","organisation","privacyRecords","businessesSummary"],"needs":[]},{"level":"insight","features":["decisionSurface","biReportDesigner","workspaceOverview","mainActivitiesOrder"],"needs":[]},{"level":"advanced","features":["environmentPairs","deployments","configurationTransfer","instanceWizard","memberEnvironments","workspaceLibrary","configurableSettings","performanceTraces"],"needs":[]}]},{"process":"assistant","levels":[{"level":"off","features":[],"needs":[]},{"level":"on","features":["recordingPrivacy","mcpAccess","taskRecorder","webMcp"],"needs":[]}]}],"catalogue_version":3,"additions":[{"addition":"door_tablet","process":"bookings","needs":"simple","or_feature":"sessions","for_places":true,"features":["kioskMode","nfcBadges","qrBadges","kioskMemberPhotos","badgeSignIn","kioskEnrolment"]},{"addition":"payment_reminders","process":"money","needs":"invoices","features":["dunning","paymentReminders","reminderEmail"]},{"addition":"carnets","process":"money","needs":"invoices","for_places":true,"features":["carnets"]},{"addition":"guest_passes","process":"money","needs":"invoices","for_places":true,"features":["guestPasses"]},{"addition":"report_design","process":"money","needs":"invoices","features":["reportDesignExchange","reportLayouts","reportTexts","letterStandard","reportDesigner"]},{"addition":"stock","process":"purchases","needs":"expenses","features":["stockManagement","stockLots","stockReceiving","stockTakeOut","stockReorder","stockReturns","stockCounts","stockCycleCounts","stockItemGroups","stockTags","stockScanning","stockTagReads","stockExpiryReport","stockHandlingUnits","stockLabels","stockCountReasons","goodsDelivery"]},{"addition":"sessions","process":"money","needs":"statements","features":["sessions","sessionPasses","sessionNotices","sessionAppointments","sessionRequests"]},{"addition":"teachers","process":"money","needs":"statements","features":["sessionRoomReservations","sessionRoomHire","sessionFreelanceFees"]},{"addition":"member_invoices","process":"money","needs":"invoices","features":["usageRecords","expenseRepartitionWizard","memberPaymentTerms","usageReport","subscriptionInvoices","usageInvoices","expenseRepartition","settlementFold","useCatalogue"]},{"addition":"quotes","process":"money","needs":"invoices","features":["customerQuotes"]},{"addition":"orders","process":"money","needs":"invoices","features":["salesOrders","oneTimeCustomers"]},{"addition":"projects","process":"money","needs":"invoices","features":["serviceFulfilment","projectSchedule"]},{"addition":"till","process":"money","needs":"invoices","features":["counterReceipts","counterTillSessions","counterOfflineCash","counterTillLayout","counterReceiptPrinter","counterEmbeddedTerminal","counterCashReasons","counterStockOnKeys","tillCategories","counterTagSales","counterTseDe","counterIscaFr"]},{"addition":"premises","process":"purchases","needs":"full","features":["premisesLease","assetRegister"]},{"addition":"sites","process":"operations","needs":"basic","features":["multiSite"]},{"addition":"client_records","process":"community","needs":"basic","features":["clientRecords"]},{"addition":"staff","process":"community","needs":"basic","features":["memberAbsences","employees"]}],"presets":[{"preset":"essentiel","levels":[{"process":"bookings","level":"simple"},{"process":"community","level":"basic"},{"process":"money","level":"statements"},{"process":"payments","level":"off"},{"process":"tax","level":"none"},{"process":"purchases","level":"none"},{"process":"presentation","level":"basic"},{"process":"operations","level":"basic"},{"process":"assistant","level":"off"}],"additions":[]},{"preset":"standard","levels":[{"process":"bookings","level":"resources"},{"process":"community","level":"organised"},{"process":"money","level":"invoices"},{"process":"payments","level":"off"},{"process":"tax","level":"none"},{"process":"purchases","level":"expenses"},{"process":"presentation","level":"branded"},{"process":"operations","level":"insight"},{"process":"assistant","level":"off"}],"additions":["payment_reminders","carnets","guest_passes","report_design","member_invoices"]},{"preset":"complet","levels":[{"process":"bookings","level":"measured"},{"process":"community","level":"organised"},{"process":"money","level":"invoices"},{"process":"payments","level":"online"},{"process":"tax","level":"books"},{"process":"purchases","level":"full"},{"process":"presentation","level":"public"},{"process":"operations","level":"advanced"},{"process":"assistant","level":"off"}],"additions":["door_tablet","payment_reminders","carnets","guest_passes","report_design","stock","member_invoices","sites","client_records","staff"]}]}$json$::jsonb;
$fn$;
revoke execute on function public.setup_level_catalogue() from public, anon, authenticated;

-- restates 1141: 51 of 178 lines change (against 1141 as 1249 patched it)
CREATE OR REPLACE FUNCTION public.setup_levels_plan(p_workspace_id uuid, p_args jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_cat jsonb := public.setup_level_catalogue();
  v_flags jsonb;
  v_country text;
  v_current jsonb;
  v_chosen jsonb;
  v_preset jsonb;
  v_changes jsonb := '[]'::jsonb;
  v_gaps jsonb := '[]'::jsonb;
  v_on text[] := '{}';
  v_off text[] := '{}';
  v_switch_on text[];
  v_switch_off text[];
  v_process text;
  v_changed boolean;
  v_rank int;
  -- #3704 the additions named in the arguments: switched whole, after the levels
  v_states jsonb;
  v_want boolean;
  v_add_on text[] := '{}';
  v_add_off text[] := '{}';
  -- what the caller names and, under it, what the preset brings
  v_args jsonb := p_args;
  v_places boolean;
  v_named text[] := '{}';
  a jsonb;
  p jsonb;
  l jsonb;
  i int;
begin
  perform public.mcp_setup_arguments(p_args, public.setup_level_arguments());
  select coalesce(feature_flags, '{}'::jsonb), country_code into v_flags, v_country
    from public.workspaces where id = p_workspace_id;
  if not found then
    perform public.refuse('DKS02', '{"reason": "workspace_unknown"}'::jsonb, 'unknown workspace');
  end if;
  select coalesce(jsonb_object_agg(e->>'process', e->>'level'), '{}'::jsonb) into v_current
    from jsonb_array_elements(public.setup_current_levels(v_flags, v_country)) e;
  v_chosen := v_current;
  if p_args ? 'preset' then
    select pr into v_preset from jsonb_array_elements(v_cat->'presets') pr
     where pr->>'preset' = p_args->>'preset';
    if v_preset is null then
      perform public.refuse('DKS02', jsonb_build_object('reason', 'preset_unknown', 'preset', p_args->>'preset'),
        'unknown preset');
    end if;
    select v_chosen || coalesce(jsonb_object_agg(e->>'process', e->>'level'), '{}'::jsonb) into v_chosen
      from jsonb_array_elements(v_preset->'levels') e;
    -- a preset respects places: a business that books none keeps bookings at none and gets no addition for places
    v_places := public.feature_raw(v_flags, 'placeBooking');
    if not v_places then
      v_chosen := v_chosen || jsonb_build_object('bookings', 'none');
    end if;
    select coalesce(jsonb_object_agg(x.item->>'addition', true), '{}'::jsonb) || p_args into v_args
      from jsonb_array_elements(v_cat->'additions') x(item)
     where v_preset->'additions' ? (x.item->>'addition') and (v_places or not x.item ? 'for_places');
  end if;
  for p in select x from jsonb_array_elements(v_cat->'processes') x loop
    v_process := p->>'process';
    if p_args ? v_process then
      if public.setup_level_rank(v_process, p_args->>v_process) < 0 then
        perform public.refuse('DKS02', jsonb_build_object('reason', 'level_unknown', 'process', v_process,
          'level', p_args->>v_process), 'unknown level');
      end if;
      v_chosen := v_chosen || jsonb_build_object(v_process, p_args->>v_process);
    end if;
  end loop;
  for p in select x from jsonb_array_elements(v_cat->'processes') x loop
    v_process := p->>'process';
    v_rank := public.setup_level_rank(v_process, v_chosen->>v_process);
    v_changed := v_chosen->>v_process is distinct from v_current->>v_process;
    if v_changed then
      v_changes := v_changes || jsonb_build_array(jsonb_build_object(
        'process', v_process, 'from', v_current->>v_process, 'to', v_chosen->>v_process));
    end if;
    for l, i in select y.l, (y.o - 1)::int from jsonb_array_elements(p->'levels') with ordinality y(l, o) loop
      -- a level carries the needs of the levels below it: their features are on too
      if i <= v_rank then
        v_gaps := v_gaps || coalesce((
          select jsonb_agg(jsonb_build_object('process', v_process, 'level', l->>'level', 'needs', n))
            from jsonb_array_elements(l->'needs') n
           where public.setup_level_rank(n->>'process', v_chosen->>(n->>'process'))
                 < public.setup_level_rank(n->>'process', n->>'level')
             -- a gap the business already has is not this change's doing and keeps it from nothing
             and not (public.setup_level_rank(v_process, v_current->>v_process) >= i
                      and public.setup_level_rank(n->>'process', v_current->>(n->>'process'))
                          < public.setup_level_rank(n->>'process', n->>'level'))), '[]'::jsonb);
      end if;
      if v_changed then
        if i <= v_rank then
          v_on := v_on || array(select jsonb_array_elements_text(l->'features'));
        else
          v_off := v_off || array(select jsonb_array_elements_text(l->'features'));
        end if;
      end if;
    end loop;
  end loop;
  -- an addition named true or false is switched whole, beside the levels; one already so is no change; one whose
  -- process stays below the level it needs is a gap, never applied (one only the preset brings is left out: what the
  -- caller names wins over it); a value that is not a boolean is a gap too.
  select coalesce(jsonb_object_agg(e->>'addition', e->>'state'), '{}'::jsonb) into v_states
    from jsonb_array_elements(public.setup_current_additions(v_flags, v_country)) e;
  for a in select x from jsonb_array_elements(coalesce(v_cat->'additions', '[]'::jsonb)) x loop
    continue when not v_args ? (a->>'addition');
    if jsonb_typeof(v_args->(a->>'addition')) is distinct from 'boolean' then
      v_gaps := v_gaps || jsonb_build_array(jsonb_build_object('addition', a->>'addition', 'needs', 'true or false'));
      continue;
    end if;
    v_want := (v_args->>(a->>'addition'))::boolean;
    if v_want and public.setup_level_rank(a->>'process', v_chosen->>(a->>'process'))
                  < public.setup_level_rank(a->>'process', a->>'needs')
       -- the feature standing in for that level (the door tablet: sessions) keeps the addition offered while it is on
       -- after the change: stored on or switched on by a level or its own addition, and not switched off by one (off
       -- wins, as in the app)
       and not (a ? 'or_feature'
                and (public.feature_raw(v_flags, a->>'or_feature') or (a->>'or_feature') = any (v_on)
                     or exists (select 1 from jsonb_array_elements(v_cat->'additions') x(item)
                                 where x.item->'features' ? (a->>'or_feature')
                                   and v_args->(x.item->>'addition') = 'true'::jsonb))
                and not (a->>'or_feature') = any (v_off)
                and not exists (select 1 from jsonb_array_elements(v_cat->'additions') x(item)
                                 where x.item->'features' ? (a->>'or_feature')
                                   and v_args->(x.item->>'addition') = 'false'::jsonb)) then
      continue when not p_args ? (a->>'addition');
      v_gaps := v_gaps || jsonb_build_array(jsonb_build_object('addition', a->>'addition',
        'needs', jsonb_build_object('process', a->>'process', 'level', a->>'needs')));
      continue;
    end if;
    if v_want then
      v_named := v_named || (a->>'addition');
      v_add_on := v_add_on || array(select jsonb_array_elements_text(a->'features'));
    else
      v_add_off := v_add_off || array(select jsonb_array_elements_text(a->'features'));
    end if;
  end loop;
  v_on := array(select f from unnest(v_on) f where not f = any (v_add_off)) || v_add_on;
  v_off := array(select f from unnest(v_off) f where not f = any (v_add_on)) || v_add_off;
  -- an addition may rest on another one (the teachers' rooms on the classes): a feature it would switch on whose parent
  -- stays off is a gap naming that parent, as the app's conflict does
  v_gaps := v_gaps || coalesce((
    select jsonb_agg(jsonb_build_object('addition', m.addition, 'needs', jsonb_build_object('feature', m.parent))
                     order by m.addition, m.parent)
      from (select distinct x.item->>'addition' as addition, e.parent
              from jsonb_array_elements(v_cat->'additions') x(item)
              cross join lateral jsonb_array_elements_text(x.item->'features') k(feature)
              join public.feature_registry_entries e on e.feature_key = k.feature
             where x.item->>'addition' = any (v_named)
               and e.parent is not null and not x.item->'features' ? e.parent
               and not public.feature_raw(v_flags, k.feature)
               and not ((public.feature_raw(v_flags, e.parent) or e.parent = any (v_on))
                        and not e.parent = any (v_off))) m), '[]'::jsonb);
  v_switch_on := array(select f from unnest(v_on) with ordinality u(f, o)
                        where not public.feature_raw(v_flags, f) and public.feature_available_in(v_country, f)
                        group by f order by min(o));
  v_switch_off := array(select f from unnest(v_off) with ordinality u(f, o)
                         where public.feature_raw(v_flags, f) and public.feature_available_in(v_country, f)
                         group by f order by min(o));
  return jsonb_build_object(
    'current', public.setup_current_levels(v_flags, v_country),
    'changes', v_changes,
    'switch_on', to_jsonb(v_switch_on),
    'switch_off', to_jsonb(v_switch_off),
    'gaps', v_gaps,
    'ready_to_apply', jsonb_array_length(v_gaps) = 0 and cardinality(v_switch_on) + cardinality(v_switch_off) > 0,
    -- off wins over on, as in the app's delta
    'flags', coalesce((select jsonb_object_agg(f, true) from unnest(v_switch_on) f), '{}'::jsonb)
             || coalesce((select jsonb_object_agg(f, false) from unnest(v_switch_off) f), '{}'::jsonb),
    'expected', coalesce((select jsonb_object_agg(f, public.feature_raw(v_flags, f))
                            from unnest(v_switch_on || v_switch_off) f), '{}'::jsonb),
    'revision', md5(v_flags::text));
end;
$function$;
revoke execute on function public.setup_levels_plan(uuid, jsonb) from public, anon, authenticated;

notify pgrst, 'reload schema';
select public.set_deskilo_schema_version(1366);
