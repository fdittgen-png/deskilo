-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- (one new kind row and its profile, and one new function; no workspace's stored flags or settings move, and the profiles
-- of the seven kinds before it are stated again as they are, so their versions and digests do not change)
--
-- An association is a kind of business of its own: a club, an association or a cooperative with members who pay a fee and
-- a board that decides. It keeps the places off, and proposes what a service company needs for its invoices, the
-- directory and the page of its members, the documents and the events, and neither a payment provider, a public page, quotes nor orders.

insert into public.business_kinds (code, sort_order) values ('association', 60)
on conflict (code) do nothing;

-- ── the profiles ──
-- Every kind whole, so that one place says what a kind switches on. The Demo is written from this block.
-- BEGIN BUSINESS KIND PROFILES (read by dart run tool/build_business_kinds.dart)
update public.business_kinds k set feature_profile = v.profile
  from (values
  ('coworking', '{"placeBooking": true, "moneyTab": true, "services": true, "invoicing": true, "workspaceOverview": true, "workspaceStatus": true, "standaloneInvoicing": true, "billingCustomers": true, "invoiceCreditNotes": true, "serviceCategories": true, "vatManagement": true, "supplyExpenses": true, "purchases": true, "configurableSettings": true}'::jsonb),
  ('studio', '{"placeBooking": false, "moneyTab": true, "services": true, "invoicing": true, "workspaceOverview": true, "workspaceStatus": true, "standaloneInvoicing": true, "billingCustomers": true, "invoiceCreditNotes": true, "serviceCategories": true, "vatManagement": true, "supplyExpenses": true, "purchases": true, "configurableSettings": true, "onlinePayments": true, "messagesHub": true, "publicListings": true, "sessions": true, "sessionPasses": true, "sessionAppointments": true, "sessionNotices": true, "sessionRequests": true, "sessionRoomReservations": true}'::jsonb),
  ('practice', '{"placeBooking": false, "moneyTab": true, "services": true, "invoicing": true, "workspaceOverview": true, "workspaceStatus": true, "standaloneInvoicing": true, "billingCustomers": true, "invoiceCreditNotes": true, "serviceCategories": true, "vatManagement": true, "supplyExpenses": true, "purchases": true, "configurableSettings": true, "onlinePayments": true, "messagesHub": true, "publicListings": true, "sessions": true, "sessionPasses": true, "sessionAppointments": true, "sessionNotices": true}'::jsonb),
  ('salon', '{"placeBooking": false, "moneyTab": true, "services": true, "invoicing": true, "workspaceOverview": true, "workspaceStatus": true, "standaloneInvoicing": true, "billingCustomers": true, "invoiceCreditNotes": true, "serviceCategories": true, "vatManagement": true, "supplyExpenses": true, "purchases": true, "configurableSettings": true, "onlinePayments": true, "messagesHub": true, "publicListings": true, "sessions": true, "sessionPasses": true, "sessionAppointments": true, "sessionNotices": true}'::jsonb),
  ('freelancer', '{"placeBooking": false, "moneyTab": true, "services": true, "invoicing": true, "workspaceOverview": true, "workspaceStatus": true, "standaloneInvoicing": true, "billingCustomers": true, "invoiceCreditNotes": true, "serviceCategories": true, "vatManagement": true, "supplyExpenses": true, "purchases": true, "configurableSettings": true, "customerQuotes": true, "serviceFulfilment": true}'::jsonb),
  ('shop', '{"placeBooking": false, "moneyTab": true, "services": true, "invoicing": true, "workspaceOverview": true, "workspaceStatus": true, "standaloneInvoicing": true, "billingCustomers": true, "invoiceCreditNotes": true, "serviceCategories": true, "vatManagement": true, "supplyExpenses": true, "purchases": true, "configurableSettings": true, "purchaseOrders": true, "stockManagement": true, "stockReceiving": true, "stockTakeOut": true, "stockLots": true, "stockReorder": true, "stockItemGroups": true, "stockScanning": true, "stockCounts": true, "counterReceipts": true, "counterTillSessions": true}'::jsonb),
  ('service', '{"placeBooking": false, "moneyTab": true, "services": true, "invoicing": true, "workspaceOverview": true, "workspaceStatus": true, "standaloneInvoicing": true, "billingCustomers": true, "invoiceCreditNotes": true, "serviceCategories": true, "vatManagement": true, "supplyExpenses": true, "purchases": true, "configurableSettings": true, "onlinePayments": true, "messagesHub": true, "publicListings": true, "customerQuotes": true, "serviceFulfilment": true}'::jsonb),
  ('association', '{"placeBooking": false, "moneyTab": true, "services": true, "invoicing": true, "workspaceOverview": true, "workspaceStatus": true, "standaloneInvoicing": true, "billingCustomers": true, "invoiceCreditNotes": true, "serviceCategories": true, "vatManagement": true, "supplyExpenses": true, "purchases": true, "configurableSettings": true, "messagesHub": true, "documents": true, "eventsTab": true, "membersDirectory": true, "memberPage": true}'::jsonb)
  ) v (code, profile)
 where k.code = v.code;
-- END BUSINESS KIND PROFILES

notify pgrst, 'reload schema';
select public.set_deskilo_schema_version(1367);
