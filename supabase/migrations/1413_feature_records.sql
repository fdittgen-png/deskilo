-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: transforming
-- apps: additive
-- Switching a function off deletes nothing, and nobody is told so. This says how many records of a function stay stored, so
-- that the question before the switch can name them. And renting a place out needs the pages of money, where the rent is seen
-- and invoiced: the registry says it now, as it says what passes and quotes need.

-- BEGIN FEATURE REGISTRY ROWS (dart run tool/build_feature_registry_sql.dart)
insert into public.feature_registry_entries (feature_key, parent, default_on, core, countries, also_needs) values
('spaceRental', 'placeBooking', false, false, null, array['moneyTab'])
on conflict (feature_key) do update set parent = excluded.parent, default_on = excluded.default_on, core = excluded.core, countries = excluded.countries, also_needs = excluded.also_needs;
-- END FEATURE REGISTRY ROWS

-- BEGIN UPGRADE 1413_feature_records.sql
-- Every business that rents places out and has switched the pages of money off: it goes on as it is under the mark, until the
-- owner has answered on Features. The pages of money are on where nobody ever chose, so there is nothing to switch on, and a
-- business that never rented a place out is not asked.
do $rentals$
declare
  r record;
begin
  perform set_config('deskilo.feature_marks', 'write', true);
  for r in select w.id from public.workspaces w
            where public.feature_effective_in(w.feature_flags || '{"spaceRentalWithoutNeeds": true}', 'spaceRental')
              and not public.feature_effective_in(w.feature_flags, 'spaceRental')
              and exists (select 1 from public.reservations b where b.workspace_id = w.id and b.rented)
            order by w.id loop
    raise notice 'business % function spaceRental: marked (moneyTab)', r.id;
    update public.workspaces w set feature_flags = w.feature_flags || '{"spaceRentalWithoutNeeds": true}' where w.id = r.id;
  end loop;
  perform set_config('deskilo.feature_marks', '', true);
end $rentals$;
-- END UPGRADE

-- The records of a function: what people of a business wrote with it, by the table its page shows. A setting, a list of choices,
-- a journal and what the server works out by itself are no records. A table belongs to one function; where several share it,
-- the third column is the word for the rows that are its own, and feature_records_v1 knows what the word means.
-- test/lint/feature_records_declared_test.dart holds this list against the functions of the app and says why the others are
-- not in it.
create function public.feature_record_sources()
returns table (feature_key text, table_name text, only_rows text) language sql immutable set search_path to 'public' as $$
  values
    ('accountingPeriods', 'book_periods', null),
    ('assetRegister', 'workspace_assets', null),
    ('billingCustomers', 'billing_parties', 'kept_customer'),
    ('carnets', 'member_credits', null),
    ('counterOfflineCash', 'counter_offline_sales', null),
    ('counterReceipts', 'counter_receipts', null),
    ('counterTillSessions', 'counter_till_sessions', null),
    ('customFields', 'workspace_field_values', null),
    ('customerItemCodes', 'customer_item_codes', null),
    ('customerQuotes', 'customer_quotes', null),
    ('dataTakeOn', 'take_on_batches', null),
    ('dunning', 'invoice_reminders', null),
    ('employees', 'employment_terms', null),
    ('expenseRepartition', 'expense_repartitions', null),
    ('externalRooms', 'room_rentals', null),
    ('goodsDelivery', 'goods_deliveries', null),
    ('guestParticipation', 'guest_participations', null),
    ('guestPasses', 'guest_passes', null),
    ('invoiceCreditNotes', 'invoices', 'credit_note'),
    ('invoicing', 'invoices', 'member_invoice'),
    ('oneTimeCustomers', 'billing_parties', 'one_time_customer'),
    ('placeBooking', 'reservations', 'own_booking'),
    ('premisesLease', 'premises_leases', null),
    ('priceNegotiations', 'price_negotiations', null),
    ('privacyRecords', 'privacy_data_stores', null),
    ('projectSchedule', 'project_tasks', null),
    ('projectTime', 'project_entries', null),
    ('purchaseOrders', 'purchase_orders', null),
    ('purchases', 'purchase_documents', null),
    ('salesOrders', 'customer_orders', null),
    ('scheduledExpenses', 'expense_schedules', null),
    ('serviceFulfilment', 'service_fulfilments', null),
    ('services', 'services', 'plain_service'),
    ('sessionAppointments', 'sessions', 'appointment'),
    ('sessionFreelanceFees', 'session_fee_statements', null),
    ('sessionPasses', 'session_entitlements', 'given_pass'),
    ('sessionRequests', 'session_join_requests', null),
    ('sessionRoomHire', 'session_room_hires', null),
    ('sessionRoomReservations', 'session_room_reservations', null),
    ('sessions', 'sessions', 'class'),
    ('spaceRental', 'reservations', 'rental'),
    ('standaloneInvoicing', 'freelance_projects', null),
    ('standaloneInvoicing', 'invoices', 'customer_invoice'),
    ('stockCounts', 'stock_counts', null),
    ('stockCycleCounts', 'stock_count_tasks', null),
    ('stockHandlingUnits', 'stock_handling_units', null),
    ('stockLots', 'stock_lots', 'named_lot'),
    ('stockManagement', 'services', 'stock_item'),
    ('stockReceiving', 'stock_receipt_allocations', null),
    ('stockReturns', 'stock_returns', null),
    ('stockTags', 'stock_tags', null),
    ('stockTakeOut', 'stock_movements', 'taken_out'),
    ('supplierContacts', 'supplier_contacts', null),
    ('vatDeclarations', 'vat_declarations', null)
$$;
revoke execute on function public.feature_record_sources() from public, anon, authenticated;

-- How many records of the functions p_keys this business has stored, for those that have any: what stays when they are
-- switched off. Only numbers, and only for whoever may switch the functions; an archived or cancelled record counts, because
-- it is kept as well. An assistant acts on switches in no other way than a person does and gets no answer here.
create function public.feature_records_v1(p_workspace uuid, p_keys text[])
returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare
  v_unknown text;
  v_out jsonb := '[]'::jsonb;
  v_feature text;
  v_source record;
  v_rows text;
  v_count bigint;
  v_records bigint;
begin
  if auth.uid() is null or public.mcp_is_delegated() or not public.has_permission(p_workspace, 'manageConfiguration') then
    raise exception 'only an owner changes the features' using errcode = 'DKN01';
  end if;
  select string_agg(coalesce(k.key, 'null'), ', ') into v_unknown
    from unnest(p_keys) k(key)
   where not exists (select 1 from public.feature_registry_entries e where e.feature_key = k.key);
  if v_unknown is not null then
    raise exception 'unknown feature key %', v_unknown using errcode = 'DKN02', detail = 'feature_key';
  end if;
  for v_feature in select e.feature_key from public.feature_registry_entries e
                    where e.feature_key = any (p_keys) order by e.feature_key collate "C" loop
    v_records := 0;
    for v_source in select s.table_name, s.only_rows from public.feature_record_sources() s where s.feature_key = v_feature loop
      v_rows := case v_source.only_rows
        when 'own_booking' then $r$not r.rented$r$
        when 'rental' then $r$r.rented$r$
        when 'class' then $r$r.origin <> 'appointment'$r$
        when 'appointment' then $r$r.origin = 'appointment'$r$
        when 'given_pass' then $r$r.source_kind <> 'migrated'$r$
        when 'member_invoice' then $r$r.source = 'monthly' and r.credit_of_invoice_id is null$r$
        when 'customer_invoice' then $r$r.source <> 'monthly' and r.credit_of_invoice_id is null$r$
        when 'credit_note' then $r$r.credit_of_invoice_id is not null$r$
        when 'stock_item' then $r$r.stockable$r$
        when 'plain_service' then $r$not r.stockable$r$
        when 'named_lot' then $r$(r.lot_code <> '' or r.expires_on is not null)$r$
        when 'taken_out' then $r$r.reason in ('consumption', 'loss')$r$
        when 'kept_customer' then $r$not exists (select 1 from public.members m where m.id = r.member_id and m.one_time)$r$
        when 'one_time_customer' then $r$exists (select 1 from public.members m where m.id = r.member_id and m.one_time)$r$
      end;
      -- a word nobody explains must not count the rows of another function
      if v_rows is null and v_source.only_rows is not null then
        raise exception 'the rows "%" of % are not explained', v_source.only_rows, v_source.table_name using errcode = 'XX000';
      end if;
      execute format('select count(*) from public.%I r where r.workspace_id = $1', v_source.table_name) || coalesce(' and ' || v_rows, '')
        into v_count using p_workspace;
      v_records := v_records + v_count;
    end loop;
    if v_records > 0 then
      v_out := v_out || jsonb_build_object('feature', v_feature, 'records', v_records);
    end if;
  end loop;
  return v_out;
end;
$$;
revoke execute on function public.feature_records_v1(uuid, text[]) from public, anon;
grant execute on function public.feature_records_v1(uuid, text[]) to authenticated;

select public.set_deskilo_schema_version(1413);
