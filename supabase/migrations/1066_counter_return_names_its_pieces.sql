-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (a feature row is added; the builtin template and the setup levels are restated; no stored flag moves)
--
-- #4372 -- a piece sold at the till comes back at the till. The counter's return of a correction may name, per line, the
-- pieces that come back (`units`: each `{"tag": ...}` or `{"piece_id": ...}`):
--   * each named piece is one the corrected sale line sold, still at the customer, and named once; otherwise the return
--     is refused with DKL08 `piece`, naming the tag. A piece that was never sold is never taken back;
--   * as many pieces are named as the line takes back (in the item's unit);
--   * each sale movement gives back the named pieces it sold, so the one stock path re-enters those pieces, at the place
--     named, as in stock.
-- A line of an item tracked piece by piece that names no pieces is refused by the stock path as before (DKG25). A line
-- that names none of any other item is unchanged: an app of the last release calls it with the same arguments and reads
-- the same answer.
-- The feature `counterTagSales` (under till sessions, off by default) is the till's reading of tags: the phone's NFC
-- reader and a tag on a batch. Selling and taking back a piece by its tag never waits for it.
-- restates 0976: 65 of 236 lines change
create or replace function public.counter_goods_return_v1(p_workspace_id uuid, p_request_id uuid, p_correction_id uuid, p_lines jsonb)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_me uuid;
  v_digest text;
  v_done jsonb;
  v_rec public.counter_receipts;
  e jsonb;
  w jsonb;
  s record;
  v_idx int := 0;
  v_line public.counter_receipt_lines;
  v_qty numeric;
  v_sold numeric;
  v_out numeric;
  v_need numeric;
  v_credit numeric;
  v_back numeric;
  v_left numeric;
  v_take numeric;
  v_to uuid;
  v_place public.stock_locations;
  v_asked jsonb := '[]'::jsonb;
  v_sales uuid[] := array[]::uuid[];
  v_seen uuid[] := array[]::uuid[];
  v_move jsonb := '[]'::jsonb;
  v_sources jsonb := '[]'::jsonb;
  v_no int := 0;
  v_return uuid;
  v_moved jsonb;
  v_result jsonb;
  -- #4372: the pieces a line names, as the pieces the corrected sale line sold
  u jsonb;
  v_units jsonb;
  v_pid uuid;
  v_code text;
  v_named uuid[];
  v_all uuid[] := array[]::uuid[];
  v_here jsonb;
begin
  v_me := public.counter_actor(p_workspace_id);
  if not public.has_permission(p_workspace_id, 'manageStock') then
    raise exception 'not allowed to take goods back into stock' using errcode = 'DKN01';
  end if;
  if not public.feature_effective(p_workspace_id, 'stockManagement') then
    raise exception 'goods are not sold here: the goods ledger is off' using errcode = 'DKL07', detail = 'goods_off';
  end if;
  if p_request_id is null or p_correction_id is null or coalesce(jsonb_typeof(p_lines), '') <> 'array' or jsonb_array_length(p_lines) = 0 then
    perform public.refuse('DKL02', null, 'a return is recorded with a request id, the correction and its lines');
  end if;
  v_digest := md5(p_correction_id::text || '|' || p_lines::text);
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'counter_goods_return', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  select * into v_rec from public.counter_receipts x where x.id = p_correction_id and x.workspace_id = p_workspace_id for update;
  if v_rec.id is null or v_rec.kind <> 'correction' or v_rec.state <> 'finalized' then
    raise exception 'a return follows a finalized correction' using errcode = 'DKL04';
  end if;
  perform public.counter_require_operation(p_workspace_id, 'correct_receipt');
  for e in select value from jsonb_array_elements(p_lines) loop
    v_idx := v_idx + 1;
    select * into v_line from public.counter_receipt_lines l
     where l.workspace_id = p_workspace_id and l.receipt_id = v_rec.id and l.id = nullif(e ->> 'corrects_line_id', '')::uuid;
    if v_line.id is null or v_line.id = any (v_seen) or (v_line.frozen ->> 'supply') <> 'goods' or v_line.item_id is null
       or v_line.frozen ->> 'kind' = 'deposit_return' then
      raise exception 'this is not a goods line of the correction' using errcode = 'DKL08', detail = jsonb_build_object('line', v_idx, 'reason', 'line_unknown')::text;
    end if;
    v_seen := v_seen || v_line.id;
    if coalesce(e ->> 'quantity', '') !~ '^[0-9]{1,12}(\.[0-9]{1,6})?$' or (e ->> 'quantity')::numeric <= 0 then
      raise exception 'this quantity is not a quantity' using errcode = 'DKL08', detail = jsonb_build_object('line', v_idx, 'reason', 'quantity')::text;
    end if;
    v_qty := (e ->> 'quantity')::numeric;
    -- the line of the sale this line credits: its quantity, in its own unit, and what it took out of stock for it, in the
    -- item's; a quantity of the line is weighed by the two, as the sale weighed it
    select o.quantity into v_sold from public.counter_receipt_lines o
     where o.workspace_id = p_workspace_id and o.receipt_id = v_rec.corrects_receipt_id and o.id = v_line.corrects_line_id;
    select coalesce(sum(m.quantity), 0) into v_out from public.stock_movements m
     where m.workspace_id = p_workspace_id and m.counter_receipt_id = v_rec.corrects_receipt_id
       and m.counter_line_id = v_line.corrects_line_id and m.reason = 'sale';
    if coalesce(v_sold, 0) <= 0 then
      v_out := 0;
    end if;
    v_need := case when v_out > 0 then round(v_qty * v_out / v_sold, 6) else 0 end;
    v_credit := case when v_out > 0 then round(v_line.quantity * v_out / v_sold, 6) else 0 end;
    -- per line of the correction: the line's own id is in the movement's links
    select coalesce(sum(m.quantity), 0) into v_back from public.stock_movements m
     where m.workspace_id = p_workspace_id and m.counter_receipt_id = v_rec.id
       and m.counter_line_id = v_line.id and m.reason = 'return_in';
    if v_qty > v_line.quantity or v_need > v_credit - v_back then
      raise exception 'more is taken back than the correction credits' using errcode = 'DKL08',
        detail = jsonb_build_object('line', v_idx, 'reason', 'return_beyond', 'left', trim_scale(
          case when v_out > 0 then least(v_line.quantity, greatest(round((v_credit - v_back) * v_sold / v_out, 6), 0))
               else v_line.quantity end)::text)::text;
    end if;
    v_to := coalesce(nullif(e ->> 'to_location_id', '')::uuid,
                     (select l.id from public.stock_locations l where l.workspace_id = p_workspace_id and l.code = 'MAIN' limit 1));
    if v_to is null then
      raise exception 'no place to put the goods back' using errcode = 'DKL07', detail = 'to_place';
    end if;
    -- #4372: the pieces that come back, named by tag or id: each one the sale line sold and still at the customer, once
    v_units := e -> 'units';
    v_named := array[]::uuid[];
    if v_units is not null and jsonb_typeof(v_units) <> 'null' then
      if jsonb_typeof(v_units) <> 'array' or jsonb_array_length(v_units) = 0 then
        raise exception 'name the pieces that come back' using errcode = 'DKL08', detail = jsonb_build_object('line', v_idx, 'reason', 'piece')::text;
      end if;
      for u in select value from jsonb_array_elements(v_units) loop
        v_code := public.stock_tag_normalize(u ->> 'tag');
        v_pid := case when u ->> 'piece_id' ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
                      then (u ->> 'piece_id')::uuid end;
        if v_pid is null and v_code is not null then
          select t.piece_id into v_pid from public.stock_tags t
           where t.workspace_id = p_workspace_id and t.code = v_code and t.state = 'active' and t.owner_kind = 'piece';
        end if;
        if v_pid is null or v_pid = any (v_all) or not exists (
             select 1 from public.stock_movement_units mu
               join public.stock_movements m on m.id = mu.movement_id and m.workspace_id = p_workspace_id
               join public.stock_tagged_units t on t.id = mu.unit_id and t.workspace_id = p_workspace_id
              where mu.workspace_id = p_workspace_id and mu.unit_id = v_pid
                and m.counter_receipt_id = v_rec.corrects_receipt_id and m.counter_line_id = v_line.corrects_line_id
                and m.reason = 'sale' and t.state = 'sold' and t.location_id = m.to_location_id
                -- the sale of this line is where the piece is now: no door brought it back from that sale (a piece back
                -- and sold again is at the customer by another sale), and it left the customer by no later movement
                and not exists (select 1 from public.stock_reversals r
                                   join public.stock_movement_units mr on mr.movement_id = r.movement_id and mr.workspace_id = p_workspace_id
                                  where r.workspace_id = p_workspace_id and r.source_movement_id = m.id and mr.unit_id = v_pid)
                and not exists (select 1 from public.stock_movement_units ml
                                   join public.stock_movements l on l.id = ml.movement_id and l.workspace_id = p_workspace_id
                                  where ml.workspace_id = p_workspace_id and ml.unit_id = v_pid
                                    and l.from_location_id = m.to_location_id and l.created_datetime > m.created_datetime)) then
          raise exception 'this piece was not sold on this line, or is back already' using errcode = 'DKL08',
            detail = jsonb_build_object('line', v_idx, 'reason', 'piece', 'tag', coalesce(v_code, u ->> 'piece_id'))::text;
        end if;
        v_named := v_named || v_pid;
        v_all := v_all || v_pid;
      end loop;
      if cardinality(v_named) <> v_need then
        raise exception 'name as many pieces as come back' using errcode = 'DKL08',
          detail = jsonb_build_object('line', v_idx, 'reason', 'piece', 'named', cardinality(v_named), 'quantity', trim_scale(v_need)::text)::text;
      end if;
    end if;
    v_sales := v_sales || v_line.corrects_line_id;
    v_asked := v_asked || jsonb_build_array(jsonb_build_object('line', v_idx, 'line_id', v_line.id, 'sale_line_id', v_line.corrects_line_id,
      'to', v_to, 'need', v_need::text, 'sold', v_sold::text, 'out', v_out::text, 'units', to_jsonb(v_named)));
  end loop;
  -- the items, then the sale movements, each in id order: the order a return by the stock door takes them in. What is
  -- still out is read only now, the rows being locked
  perform 1 from public.services i
   where i.workspace_id = p_workspace_id
     and i.id in (select m.item_id from public.stock_movements m
                   where m.workspace_id = p_workspace_id and m.counter_receipt_id = v_rec.corrects_receipt_id
                     and m.counter_line_id = any (v_sales) and m.reason = 'sale')
   order by i.id for update;
  perform 1 from public.stock_movements m
   where m.workspace_id = p_workspace_id and m.counter_receipt_id = v_rec.corrects_receipt_id
     and m.counter_line_id = any (v_sales) and m.reason = 'sale'
   order by m.id for update;
  for w in select value from jsonb_array_elements(v_asked) loop
    v_idx := (w ->> 'line')::int;
    -- the place is a real one of this business: the answers the generic mode gave
    select * into v_place from public.stock_locations l
     where l.id = (w ->> 'to')::uuid and l.workspace_id = p_workspace_id and l.active;
    if v_place.id is null then
      raise exception 'line %: a move goes from one place of this business to another', v_idx using errcode = 'DKG05';
    end if;
    if public.stock_place_is_virtual(v_place.id) then
      perform public.stock_config_refuse(format('lines[%s]', v_idx - 1), 'reason_places');
    end if;
    v_need := (w ->> 'need')::numeric;
    v_sold := (w ->> 'sold')::numeric;
    v_out := (w ->> 'out')::numeric;
    v_left := v_need;
    -- the sale's movements in the order the sale made them, each for what is still out on it
    for s in
      select m.id, m.item_id, m.variant_id, m.lot_id, m.to_location_id,
             m.quantity - coalesce((select sum(r.quantity) from public.stock_reversals r
                                     where r.workspace_id = p_workspace_id and r.source_movement_id = m.id), 0) as still_out
        from public.stock_movements m
       where m.workspace_id = p_workspace_id and m.counter_receipt_id = v_rec.corrects_receipt_id
         and m.counter_line_id = (w ->> 'sale_line_id')::uuid and m.reason = 'sale'
       order by m.line_no, m.part, m.id
    loop
      continue when s.still_out <= 0 or v_left <= 0;
      v_here := null;
      if jsonb_array_length(w -> 'units') > 0 then
        -- #4372: from this movement, the named pieces it sold, and only those
        select coalesce(jsonb_agg(jsonb_build_object('piece_id', mu.unit_id) order by mu.unit_id), '[]'::jsonb) into v_here
          from public.stock_movement_units mu
         where mu.workspace_id = p_workspace_id and mu.movement_id = s.id
           and mu.unit_id in (select (x #>> '{}')::uuid from jsonb_array_elements(w -> 'units') x);
        continue when jsonb_array_length(v_here) = 0;
        v_take := least(s.still_out, jsonb_array_length(v_here));
      else
        v_take := least(s.still_out, v_left);
      end if;
      v_left := v_left - v_take;
      v_no := v_no + 1;
      v_move := v_move || jsonb_build_array(jsonb_strip_nulls(jsonb_build_object(
        'item_id', s.item_id, 'variant_id', s.variant_id, 'lot_id', s.lot_id, 'from', s.to_location_id, 'to', v_place.id,
        'quantity', trim_scale(v_take)::text, 'line_no', v_no, 'expired_ack', true, 'counter_line_id', w ->> 'line_id',
        'units', v_here)));
      v_sources := v_sources || jsonb_build_array(jsonb_build_object('line_no', v_no, 'source', s.id,
        'quantity', trim_scale(v_take)::text, 'remaining', trim_scale(s.still_out - v_take)::text));
    end loop;
    if v_need <= 0 or v_left > 0 then
      raise exception 'these goods are not at the customer any more' using errcode = 'DKL08',
        detail = jsonb_build_object('line', v_idx, 'reason', 'already_back', 'left', trim_scale(
          case when v_out > 0 then round((v_need - v_left) * v_sold / v_out, 6) else 0 end)::text)::text;
    end if;
  end loop;
  perform set_config('deskilo.counter_links', 'on', true);
  v_moved := public.stock_apply_lines(p_workspace_id, v_me, p_request_id, v_move, 'return_in', now(),
                                      jsonb_build_object('counter_receipt_id', v_rec.id), 'return');
  perform set_config('deskilo.counter_links', 'off', true);
  -- recorded as the return it is: one return, one reversal per sale movement, each naming the movement that brought it back
  v_return := md5('counter_return:' || p_request_id::text)::uuid;
  insert into public.stock_returns (workspace_id, return_id, kind, digest, request_id, actor_member_id, occurred_at, result)
  values (p_workspace_id, v_return, 'customer', v_digest, p_request_id, v_me, now(),
          jsonb_build_object('return_id', v_return, 'kind', 'customer', 'counter_receipt_id', v_rec.id, 'lines', (
            select jsonb_agg(jsonb_build_object(
                     'return_line_id', md5('counter_return_line:' || p_request_id::text || ':' || (x ->> 'source'))::uuid,
                     'movement_id', mv ->> 'id', 'source_movement_id', x ->> 'source', 'quantity', x ->> 'quantity',
                     'remaining', x ->> 'remaining')
                     order by (x ->> 'line_no')::int)
              from jsonb_array_elements(v_sources) x
              join jsonb_array_elements(v_moved) mv on (mv ->> 'line_no')::int = (x ->> 'line_no')::int)));
  insert into public.stock_reversals (workspace_id, return_id, return_line_id, kind, source_movement_id, movement_id, quantity)
  select p_workspace_id, v_return, md5('counter_return_line:' || p_request_id::text || ':' || (x ->> 'source'))::uuid, 'customer',
         (x ->> 'source')::uuid, (mv ->> 'id')::uuid, (x ->> 'quantity')::numeric
    from jsonb_array_elements(v_sources) x
    join jsonb_array_elements(v_moved) mv on (mv ->> 'line_no')::int = (x ->> 'line_no')::int;
  v_result := jsonb_build_object('correction_id', v_rec.id, 'movements', jsonb_array_length(v_moved), 'replayed', false);
  return public.purchase_request_end(p_workspace_id, p_request_id, 'counter_goods_return', v_digest, v_result);
end;
$fn$;
revoke execute on function public.counter_goods_return_v1(uuid, uuid, uuid, jsonb) from public, anon;
grant execute on function public.counter_goods_return_v1(uuid, uuid, uuid, jsonb) to authenticated;


-- ── 2. the feature: the till reads tags (counterTagSales, under till sessions, off by default) ──
-- BEGIN FEATURE REGISTRY ROWS (dart run tool/build_feature_registry_sql.dart)
insert into public.feature_registry_entries (feature_key, parent, default_on, core, countries) values
('counterTagSales', 'counterTillSessions', false, false, null)
on conflict (feature_key) do update set parent = excluded.parent, default_on = excluded.default_on, core = excluded.core, countries = excluded.countries;
-- END FEATURE REGISTRY ROWS

-- the configuration transfer carries the flag (dart run tool/build_template_field_registry_sql.dart)
-- BEGIN TEMPLATE FIELD ROWS (dart run tool/build_template_field_registry_sql.dart)
insert into public.template_field_entries (field_id, entry) values
('workspace.feature_flags.counterTagSales', '{"entity":"features","type":"boolean","portability":"literal","absent":"registry_default","depends_on":["workspace.feature_flags.counterTillSessions"],"process":"membershipCommerce"}')
on conflict (field_id) do update set entry = excluded.entry;
-- END TEMPLATE FIELD ROWS

-- ── 3. the builtin association template writes the feature flags: it names every feature of the tree, counterTagSales among them (dart run tool/build_builtin_templates.dart) ──
-- restates 1065
insert into public.workspace_templates
  (key, name, description, sort_order, visibility, schema_version, template_version,
   tags, entities, configuration, floor_plan)
values (
  'association_fr',
  'Association de coworking (France)',
  'Pour une association de coworking en France : demi-journées de 7 h à 13 h et de 13 h à 19 h du lundi au vendredi, jours fériés de l''année et de la suivante, cotisations à 50 % et 100 %, deux carnets prépayés pour qui ne cotise pas, les rôles du bureau, un calendrier où se prennent les validations, les mots de l''association, et deux étages prêts à réserver.',
  1,
  'builtin',
  1,
  1,
  array['association', 'coworking', 'france'],
  array['identity', 'tariffs', 'credit_products', 'floor_plan', 'booking_rules', 'closure_days', 'lexicon', 'workspace_roles', 'features'],
  $cfg${"workspace":{"default_locale":"fr","vat_regime":"not_subject","booking_rules":{"granularity":"half_day","open_weekdays":[1,2,3,4,5],"work_start_minutes":420,"half_boundary_minutes":780,"work_end_minutes":1140,"max_series_days":180,"advance_horizon_days":90,"max_duration_minutes":1440,"min_duration_minutes":30},"subscription_levels":{"allow_custom":false,"extra_levels":[],"enabled_presets":[50,100]},"feature_flags":{"accessorySupplements":false,"accountingBook":false,"accountingConnectors":false,"accountingExportProfiles":false,"accountingPeriods":false,"adminInvoicing":false,"adminLevelAssign":false,"adminSeatBlocking":false,"assetRegister":false,"autoCheckInOut":false,"badgeSignIn":false,"bankImport":false,"biReportDesigner":false,"billingCustomers":false,"bookForOthers":true,"bookingGate":true,"bookingPolicies":true,"calendarFileExport":true,"calendarHub":true,"calendarTab":true,"calendarValidations":true,"calendarViews":true,"capacityKpi":false,"captureProtection":true,"carnets":true,"coOwner":false,"configurableSettings":false,"configurationTransfer":false,"counterCashReasons":false,"counterEmbeddedTerminal":false,"counterOfflineCash":false,"counterReceiptPrinter":false,"counterReceipts":false,"counterStockOnKeys":false,"counterTagSales":false,"counterTillLayout":false,"counterTillSessions":false,"customFields":false,"customRoles":true,"customerQuotes":false,"dataAccessLog":false,"dataExport":true,"dataReport":true,"decisionSurface":false,"deletionRequests":true,"demoMode":false,"deployments":false,"documents":true,"dunning":false,"einvoiceCustomerDelivery":false,"environmentPairs":false,"eventsTab":false,"expenseCategories":false,"expenseRepartition":false,"expenseRepartitionWizard":false,"externalRooms":false,"financeFaces":true,"foreignCurrencyPurchases":false,"formHelpHints":true,"guestParticipation":false,"guestPasses":false,"holidayImport":false,"inputVat":false,"instanceWizard":false,"invoiceAddressWindow":false,"invoiceCreditNotes":false,"invoiceEmail":false,"invoiceJourney":false,"invoicePdfTemplate":false,"invoiceSettlement":false,"invoicing":true,"invoicingWizard":false,"kioskEnrolment":false,"kioskMemberPhotos":false,"kioskMode":false,"letterStandard":false,"levelBooking":false,"managedProfileAccess":false,"managedProfiles":false,"mcpAccess":false,"meetingRooms":false,"memberAccountMenu":false,"memberDataExport":true,"memberEnvironments":false,"memberGettingStarted":true,"memberNotifications":true,"memberOrigin":false,"memberPage":false,"memberPaymentTerms":false,"memberReports":false,"membersDirectory":false,"messageForwarding":true,"messageGestures":true,"messageMentions":true,"messagesHub":true,"moneyTab":true,"mtdSubmission":false,"multiSite":false,"navigationStyle":true,"nfcBadges":false,"nfcSeatTags":false,"notificationGrouping":false,"numberSequences":false,"onlinePayments":false,"organisation":true,"parking":false,"paymentReminders":false,"paymentTermProfiles":false,"pdfExport":true,"personalInfo":true,"personalShell":false,"placeBooking":true,"placeFeedback":true,"planDecor":true,"planMemberPhotos":false,"planObjectDelete":true,"premisesLease":false,"priceNegotiations":false,"privacyRecords":false,"publicHolidays":false,"publicListings":false,"purchaseAnalytics":false,"purchaseOrders":false,"purchases":false,"pushNotifications":true,"qrBadges":false,"quickSearch":true,"recapitulativeStatement":false,"recordingPrivacy":false,"regionalFormats":true,"reminderEmail":false,"reportDesignExchange":false,"reportDesigner":false,"reportLayouts":false,"reportTexts":false,"richMessageRefs":true,"roleAssignment":true,"roleManagement":true,"salesTax":false,"scheduledExpenses":false,"seatDayTimeline":true,"seriesBooking":true,"serviceCategories":false,"serviceFulfilment":false,"services":true,"sessions":false,"settlementFold":false,"setupGuide":true,"singleRoomLevelNames":true,"spaceInquiries":true,"spaceQrCodes":true,"standaloneInvoicing":false,"stockCountReasons":false,"stockCounts":false,"stockCycleCounts":false,"stockExpiryReport":false,"stockHandlingUnits":false,"stockItemGroups":false,"stockLabels":false,"stockLots":false,"stockManagement":false,"stockReceiving":false,"stockReorder":false,"stockReturns":false,"stockScanning":false,"stockTagReads":false,"stockTags":false,"stockTakeOut":false,"subscriptionInvoices":false,"supplierContacts":false,"supplyClassification":false,"supplyExpenses":false,"taskRecorder":false,"tillCategories":false,"uiAnimations":true,"uniqueMonograms":true,"unitsOfMeasure":false,"usageInvoices":false,"usageRecords":false,"usageReport":false,"validationChain":false,"validationScopes":false,"vatCounterparty":false,"vatDeclarations":false,"vatFilingProfiles":false,"vatGroups":false,"vatManagement":false,"vatRateHistory":false,"vatReport":false,"viesVerification":false,"webMcp":false,"whatsappIntegration":false,"workingHours":true,"workspaceBranding":false,"workspaceLibrary":false,"workspaceOverview":false,"workspaceStatus":false,"workspaceVocabulary":true},"lexicon":{"fr":{"spaceKindSeat":"Place","spaceKindLevel":"Étage","shellReserveButton":"Réservations"}}},"tables":{"fee_bands":[{"from_pct":0,"to_pct":50,"fee_cents":5000,"overage_fee_cents":0},{"from_pct":50,"to_pct":100,"fee_cents":10000,"overage_fee_cents":0}],"workspace_roles":[{"key":"tresorier","names":{"fr":"Trésorier·ère","en":"Treasurer","de":"Kassenwart","es":"Tesorero/a","it":"Tesoriere"},"permissions":["viewFinances","issueInvoices","manageBilling","approveExpenses","exportData"],"sort_order":1,"active":true},{"key":"secretaire","names":{"fr":"Secrétaire","en":"Secretary","de":"Schriftführer","es":"Secretario/a","it":"Segretario"},"permissions":["manageMembers","manageDocuments","viewPersonalData"],"sort_order":2,"active":true},{"key":"referent_salle","names":{"fr":"Référent·e de salle","en":"Room steward","de":"Raumverantwortlicher","es":"Responsable de sala","it":"Referente di sala"},"permissions":["manageReservations","manageValidation","operateKiosk"],"sort_order":3,"active":true}],"credit_products":[{"name":"Carnet 10 demi-journées","half_days":10,"price_cents":5000,"validity_months":null,"active":true,"sort_order":1},{"name":"Carnet 20 demi-journées","half_days":20,"price_cents":8000,"validity_months":null,"active":true,"sort_order":2}]},"holidays":{"years":2}}$cfg$::jsonb,
  $tpl$[{"name":"Rez-de-chaussée","sort_order":0,"bookable_as_whole":false,"price_cents":0,"background_path":"","site":null,"images":[],"offices":[{"name":"Salle principale","color":0,"bookable_as_whole":true,"price_cents":0,"x":0,"y":0,"w":40,"h":24,"desks":[{"name":"Table 1","x":2,"y":2,"w":14,"h":8,"bookable_as_whole":true,"price_cents":0,"seats":[{"name":"A1","x":4,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]},{"name":"A2","x":12,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]}]},{"name":"Table 2","x":22,"y":2,"w":14,"h":8,"bookable_as_whole":true,"price_cents":0,"seats":[{"name":"B1","x":24,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]},{"name":"B2","x":32,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]}]}]}]},{"name":"Étage","sort_order":1,"bookable_as_whole":false,"price_cents":0,"background_path":"","site":null,"images":[],"offices":[{"name":"Salle du haut","color":0,"bookable_as_whole":true,"price_cents":0,"x":0,"y":0,"w":40,"h":24,"desks":[{"name":"Table 3","x":2,"y":2,"w":14,"h":8,"bookable_as_whole":true,"price_cents":0,"seats":[{"name":"C1","x":4,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]},{"name":"C2","x":12,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]}]},{"name":"Table 4","x":22,"y":2,"w":14,"h":8,"bookable_as_whole":true,"price_cents":0,"seats":[{"name":"D1","x":24,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]},{"name":"D2","x":32,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]}]}]}]}]$tpl$::jsonb
)
on conflict (key) where owner_workspace_id is null do update
  set name = excluded.name,
      description = excluded.description,
      sort_order = excluded.sort_order,
      schema_version = excluded.schema_version,
      template_version = public.workspace_templates.template_version + 1,
      tags = excluded.tags,
      entities = excluded.entities,
      configuration = excluded.configuration,
      floor_plan = excluded.floor_plan;

-- ── 4. the setup levels name counterTagSales (dart run tool/build_setup_steps.dart, #2923) ──
-- restates 1065
create or replace function public.setup_level_catalogue()
returns jsonb language sql immutable set search_path = public as $fn$
  select $json${"processes":[{"process":"bookings","levels":[{"level":"none","features":[],"needs":[]},{"level":"simple","features":["seriesBooking","bookForOthers","spaceQrCodes","workingHours","planObjectDelete","bookingPolicies","seatDayTimeline","bookingGate","singleRoomLevelNames","calendarFileExport","placeFeedback","planDecor","placeBooking"],"needs":[]},{"level":"resources","features":["adminSeatBlocking","levelBooking","adminLevelAssign","planMemberPhotos","multiSite","publicHolidays","holidayImport","guestParticipation","meetingRooms","parking","externalRooms"],"needs":[]},{"level":"measured","features":["kioskMode","nfcBadges","autoCheckInOut","nfcSeatTags","qrBadges","kioskMemberPhotos","badgeSignIn","capacityKpi","kioskEnrolment"],"needs":[]}]},{"process":"community","levels":[{"level":"basic","features":["calendarTab","eventsTab","pushNotifications","membersDirectory","memberNotifications","deletionRequests","roleManagement","notificationGrouping","calendarHub","richMessageRefs","personalInfo","messageGestures","calendarViews","messagesHub","memberPage","messageForwarding","captureProtection","roleAssignment","messageMentions"],"needs":[]},{"level":"organised","features":["whatsappIntegration","coOwner","validationScopes","validationChain","calendarValidations","managedProfiles","managedProfileAccess","memberOrigin","customRoles","customFields"],"needs":[]}]},{"process":"money","levels":[{"level":"none","features":[],"needs":[]},{"level":"statements","features":["moneyTab","services","accessorySupplements","memberReports","dataAccessLog","financeFaces","priceNegotiations","serviceCategories"],"needs":[]},{"level":"invoices","features":["invoicing","adminInvoicing","invoicePdfTemplate","invoiceAddressWindow","dunning","paymentReminders","usageRecords","reportDesignExchange","reportLayouts","numberSequences","workspaceStatus","memberPaymentTerms","reportTexts","usageReport","letterStandard","subscriptionInvoices","usageInvoices","invoiceSettlement","invoiceJourney","reportDesigner","invoicingWizard","settlementFold","carnets","guestPasses","reminderEmail","invoiceEmail","standaloneInvoicing","billingCustomers","customerQuotes","serviceFulfilment","paymentTermProfiles","invoiceCreditNotes","sessions"],"needs":[]}]},{"process":"payments","levels":[{"level":"off","features":[],"needs":[]},{"level":"online","features":["onlinePayments"],"needs":[{"process":"money","level":"statements"}]}]},{"process":"tax","levels":[{"level":"none","features":[],"needs":[]},{"level":"vat","features":["vatManagement","vatDeclarations","vatGroups","vatRateHistory","vatCounterparty","vatReport","supplyClassification","viesVerification","recapitulativeStatement","inputVat","salesTax","vatFilingProfiles"],"needs":[{"process":"money","level":"invoices"}]},{"level":"books","features":["einvoiceCustomerDelivery","accountingBook","accountingPeriods","accountingConnectors","bankImport","mtdSubmission","accountingExportProfiles"],"needs":[{"process":"money","level":"invoices"}]}]},{"process":"purchases","levels":[{"level":"none","features":[],"needs":[]},{"level":"expenses","features":["supplyExpenses","expenseRepartitionWizard","scheduledExpenses","expenseRepartition","expenseCategories","supplierContacts"],"needs":[{"process":"money","level":"invoices"}]},{"level":"full","features":["purchases","premisesLease","assetRegister","purchaseAnalytics","foreignCurrencyPurchases","purchaseOrders","stockManagement","stockLots","stockReceiving","stockTakeOut","stockReorder","stockReturns","stockCounts","stockCycleCounts","stockItemGroups","stockTags","stockScanning","counterReceipts","counterTillSessions","stockTagReads","stockExpiryReport","stockHandlingUnits","counterOfflineCash","unitsOfMeasure","counterTillLayout","counterReceiptPrinter","counterEmbeddedTerminal","counterCashReasons","stockLabels","counterStockOnKeys","tillCategories","stockCountReasons","counterTagSales"],"needs":[{"process":"money","level":"invoices"}]}]},{"process":"presentation","levels":[{"level":"basic","features":["uniqueMonograms"],"needs":[]},{"level":"branded","features":["workspaceVocabulary","workspaceBranding"],"needs":[]},{"level":"public","features":["publicListings","spaceInquiries"],"needs":[]}]},{"process":"operations","levels":[{"level":"basic","features":["pdfExport","dataExport","documents","formHelpHints","uiAnimations","regionalFormats","memberDataExport","navigationStyle","demoMode","memberAccountMenu","memberGettingStarted","setupGuide","dataReport","quickSearch","organisation","privacyRecords"],"needs":[]},{"level":"insight","features":["decisionSurface","biReportDesigner","workspaceOverview"],"needs":[]},{"level":"advanced","features":["environmentPairs","deployments","configurationTransfer","instanceWizard","memberEnvironments","workspaceLibrary","configurableSettings"],"needs":[]}]},{"process":"assistant","levels":[{"level":"off","features":[],"needs":[]},{"level":"on","features":["recordingPrivacy","mcpAccess","taskRecorder","webMcp"],"needs":[]}]}],"presets":[{"preset":"essentiel","levels":[{"process":"bookings","level":"simple"},{"process":"community","level":"basic"},{"process":"money","level":"statements"},{"process":"payments","level":"off"},{"process":"tax","level":"none"},{"process":"purchases","level":"none"},{"process":"presentation","level":"basic"},{"process":"operations","level":"basic"},{"process":"assistant","level":"off"}]},{"preset":"standard","levels":[{"process":"bookings","level":"resources"},{"process":"community","level":"organised"},{"process":"money","level":"invoices"},{"process":"payments","level":"off"},{"process":"tax","level":"none"},{"process":"purchases","level":"expenses"},{"process":"presentation","level":"branded"},{"process":"operations","level":"insight"},{"process":"assistant","level":"off"}]},{"preset":"complet","levels":[{"process":"bookings","level":"measured"},{"process":"community","level":"organised"},{"process":"money","level":"invoices"},{"process":"payments","level":"online"},{"process":"tax","level":"books"},{"process":"purchases","level":"full"},{"process":"presentation","level":"public"},{"process":"operations","level":"advanced"},{"process":"assistant","level":"off"}]}]}$json$::jsonb;
$fn$;
revoke execute on function public.setup_level_catalogue() from public, anon, authenticated;

notify pgrst, 'reload schema';
select public.set_deskilo_schema_version(1066);
