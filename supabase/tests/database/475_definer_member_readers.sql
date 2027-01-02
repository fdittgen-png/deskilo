-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4164 A1 (0821): a customer-only subject is a members row with status
-- 'customer' and no login. Every server function that runs with its definer's
-- rights and reads public.members either cannot reach such a row, or is listed
-- below with why a customer is a legitimate target of it. Read from the
-- database itself: every routine with SECURITY DEFINER, whatever wrote or
-- patched it, keyed by its signature. A reader that no rule below places fails
-- until it is placed or listed with its reason.
--
-- The rules, each checked against the function's source:
--   service      not executable by a signed-in client: no one can ask it.
--   own row      every read of members is by `user_id = auth.uid()`: a customer
--                has no login, so no caller is one.
--   status gate  every read of members names status = / in active, paused or
--                pending (never `<>`: a customer is none of those).
-- The patterns are about the members row itself: qualified by the alias each read
-- gives it (comma joins counted), or unqualified where a read has none. A function
-- that names 'customer' is not placed by that: it is listed too.
-- What no rule places is listed with its reason. The list is closed both ways.
begin;
select plan(7);

create temp table listed (sig text primary key, reason text not null check (length(reason) > 0));
insert into listed (sig, reason) values
  ('absence_sessions_v1(uuid,uuid)',
   'the classes one absence touches, for whoever reads that absence: the name of each person booked, a customer too, under viewRoster or manageServices, who see the bookings of a class; everybody else reads their number'),
  ('absences_v1(uuid,date,date)',
   'the absences the caller reads, each with the name of whoever is away: only an active member is away, never a customer-only subject'),
  ('business_move_owner_code_v1(uuid,uuid)',
   'the owner alone, with the second factor (business_move_owner_step): the one record the code is for, held or free; it answers with the code and never with a member'),
  ('business_move_people_v1(uuid)',
   'the owner alone, with the second factor (business_move_owner_require): the list of who has come since the move and who has not, which has to name the ones who left as well'),
  ('business_old_records_v1(uuid)',
   'the owner alone (business_old_records_owner): how many people still have a sign-in in the business that moved, a number and no name; paused ones count, for their sign-in ends too'),
  ('business_move_undo_v1(uuid,uuid,text)',
   'the owner alone, with the second factor (business_move_owner_step): the record whose membership ends and what the same coming brought in the other room; it answers with no member'),
  ('client_record_create_v1(uuid,uuid,uuid,text,text,uuid)',
   'a new client record, under writeClientRecords and the reach to the client: the client''s row is only locked, against the erasure of their membership at the same moment, and nothing of it is told'),
  ('client_record_disposal_preview_v1(uuid,date)',
   'which client records are due, under administerClientRecords, which reads every client record: members are read only to name the client of each'),
  ('client_record_disposal_run_v1(uuid,uuid,jsonb)',
   'the disposal of previewed client records, under administerClientRecords: the client''s row is only locked before the record, in the order of the erasure of a membership, and nothing of it is told'),
  ('client_record_holds_v1(uuid,jsonb)',
   'names the client a held record is about, a customer without an account included, to whoever administers the records; who placed the hold was a member with that right'),
  ('client_record_reads_v1(uuid,uuid,uuid,jsonb)',
   'who read a client''s record, under auditClientRecords, which nobody but the owner holds by default: members are read only to name the reader, one who left too, whose id the read itself carries; the client stays an id'),
  ('employee_bank_save_v1(uuid,uuid,uuid,integer,text,text,text)',
   'a person''s bank account, under managePay: their row is only locked, against the erasure of their membership at the same moment, a customer without an account is refused, and nothing of the row is told'),
  ('employment_end_v1(uuid,uuid,uuid,integer,date)',
   'the end of a person''s employment, under managePay: their row is only locked, and a customer without an account is refused'),
  ('employment_term_save_v1(uuid,uuid,uuid,integer,uuid,date,date,bigint,text,text,integer,text)',
   'a person''s employment terms, under managePay: their row is only locked, and a customer without an account is refused'),
  ('employment_terms_v1(uuid,uuid)',
   'the employment of one member or of all: the caller''s own row, and whether the person named is of this business and no customer; everybody else finds the page closed, and a person is told by their id only'),
  ('customer_order_history_v1(uuid,uuid,integer,jsonb)',
   'who moved one order of the business, under the right to issue or to read finances (customer_orders_readable): members are read only to name the member who acted, whose id the order''s own rows already carry'),
  ('class_feed_v1(uuid,integer,uuid)',
   'the classes the caller may see: members are joined only to name a class''s teacher and to find the caller''s own bookings; no other member''s data is returned (#4993)'),
  ('class_passes_v1(uuid)',
   'the passes the caller bought online: members are read only for the caller''s own rows, beside the guest record keyed to their account (class_guest_keys); no other person''s purchase is returned'),
  ('class_reserve_v1(uuid,uuid,uuid)',
   'the caller''s own member row, or the guest record keyed to their account (class_guest_keys), to book one place; returns the booking state only (#4993)'),
  ('my_finance_overview_v2()',
   'the caller''s own financial subjects only: their member rows and the subjects of their live billing grants (my_finance_subjects)'),
  ('my_financial_activity_v2(text,timestamp with time zone,uuid)',
   'the caller''s own financial subjects only: their member rows and the subjects of their live billing grants (my_finance_subjects)'),
  ('billing_customers_v1(uuid,boolean)',
   'the business''s billing customers, read under manageBillingCustomers or a finance right (billing_customers_readable): a customer-only subject is its purpose; one-time customers only when asked'),
  ('sales_policies_v1(uuid,text,uuid)',
   'whether partial deliveries are allowed to one member of the business, under the rights that read its customers or its orders; members are read only to know the identity is the business''s'),
  ('set_sales_policy_v1(uuid,text,uuid,text,boolean)',
   'allows or stops partial deliveries to one customer of the business, under manageBillingCustomers (billing_manage_guard): a customer-only subject is its purpose'),
  ('save_customer_item_code_v1(uuid,uuid,integer,uuid,jsonb)',
   'writes what one customer of the business calls an item, under manageStock and the right to read the customers (billing_customers_readable): a customer-only subject is its purpose, and the row is only locked'),
  ('customer_item_code_resolve_v1(uuid,uuid,text)',
   'what a code means on an order for one customer of the business, under issueInvoices: members are read only to know the subject is the business''s, and nothing of the row is told'),
  ('set_customer_group_v1(uuid,uuid,uuid)',
   'puts one customer of the business in a group, under manageBillingCustomers (billing_manage_guard): a customer-only subject is its purpose'),
  ('customer_addresses_v1(uuid,uuid)',
   'the addresses of one customer of the business, read under manageBillingCustomers or a finance right (billing_customers_readable): members are read only to know the subject is a customer of the business'),
  ('save_customer_vat_number_v1(uuid,uuid,text)',
   'writes a VAT number of one customer, under the right its first number asks for: a customer-only subject is its purpose'),
  ('save_customer_address_v1(uuid,uuid,uuid,jsonb)',
   'writes an address of one customer of the business, under manageBillingCustomers (billing_manage_guard): a customer-only subject is its purpose'),
  ('archive_customer_address_v1(uuid,uuid,uuid,boolean,integer)',
   'archives an address of one customer of the business, under manageBillingCustomers (billing_manage_guard): a customer-only subject is its purpose'),
  ('keep_one_time_customer_v1(uuid,uuid)',
   'turns one customer of the business into a regular one, under manageBillingCustomers (billing_manage_guard): a customer-only subject is its purpose'),
  ('order_line_price_v1(uuid,uuid,uuid,uuid,text,numeric,date,text,numeric)',
   'the price of one item for one customer, under the right to issue (customer_order_actor, or customer_quote_actor without sales orders): members are read only to refuse a customer of another business; a customer-only subject is a legitimate target, the seller quotes and bills it'),
  ('take_bank_line_payment_v1(uuid,uuid,uuid)',
   'names the subject whose payment money in on a bank line is, under the right to match payments (bank_import_actor): a customer-only subject is a legitimate payer; one of another business or departed is refused (#5136)'),
  ('feature_records_v1(uuid,text[])',
   'counts the records of a function under manageConfiguration: members are read only to tell the customers met once from those on file; no row, no name'),
  ('till_in_returns_v1(uuid,date,date)',
   'what the returns hold of the till, under viewFinances or exportData: of the customer a receipt names only whether they are a business or a private person decides, and the answer names the receipt, never the customer'),
  ('vat_declaration_take_till_v1(uuid)',
   'an owner takes the till of a declared period into the next return: command_actor lets only an active member through, and members is read once more to see that this one is an owner'),
  ('workspace_readiness(uuid)',
   'counts under the configuration right; no row, no name'),
  ('save_purchase_draft_v1(uuid,uuid,integer,jsonb)',
   'checks that a purchase''s payer and submitter ids are of this business under the purchases right; the purchase is the business''s own record and grants the subject nothing'),
  ('set_co_owner(uuid,text)',
   'sets the co-owner state of one subject id: frozen for a customer-only row (members_customer_frozen)'),
  ('schedule_member_pause(uuid,date,date,uuid)',
   'a dated pause of one subject id under the right to manage members: a customer-only row never changes status by a command (members_customer_frozen)'),
  ('request_member_status_change(uuid,text,uuid)',
   'a member''s own request to pause or leave, by login; a customer-only subject has none, and its status never changes by a command (members_customer_frozen)'),
  ('admin_create_reservation_for(uuid,uuid,uuid,timestamp with time zone,timestamp with time zone,uuid)',
   'checks whether the member it books for has a login: returns the id of the request; a customer-only subject is refused, being no active member'),
  ('move_reservation(uuid,uuid,uuid,uuid,uuid,uuid,timestamp with time zone,timestamp with time zone)',
   'writes or checks: returns nothing, or a refusal about a booking the caller may change (booking_change_grant); reads its holder and who acts'),
  ('update_reservation(uuid,timestamp with time zone,timestamp with time zone)',
   'writes or checks: returns nothing, or a refusal about a booking the caller may change (booking_change_grant); reads its holder and who acts'),
  ('respond_to_event(uuid,boolean)',
   'the caller''s own rows, by login: a customer-only subject has no login'),
  ('my_inbox()',
   'the caller''s own rows, by login: a customer-only subject has no login'),
  ('negotiated_item_price(uuid,text,uuid)',
   'by one subject id, under an explicit finance or customer right: a customer-only subject is a legitimate target, the seller bills it'),
  ('member_price_negotiation(uuid)',
   'by one subject id, under an explicit finance or customer right: a customer-only subject is a legitimate target, the seller bills it'),
  ('member_employment_status(uuid,boolean)',
   'sets employment of one subject id: refused for a customer-only row by the employment table''s trigger'),
  ('member_statement(uuid,text)',
   'by one subject id, under an explicit finance or customer right: a customer-only subject is a legitimate target, the seller bills it'),
  ('member_account(uuid)',
   'by one subject id, under an explicit finance or customer right: a customer-only subject is a legitimate target, the seller bills it'),
  ('assign_workspace_role(uuid,uuid,boolean)',
   'assigns a custom role to one subject id: refused for a customer-only row by the role-members table''s trigger'),
  ('billing_customer_archive_v1(uuid,uuid,boolean,integer)',
   'archives or takes back one billing customer under manageBillingCustomers (status customer only; a member subject is answered as unknown)'),
  ('billing_access_invite_v1(uuid,uuid,uuid)',
   'invites one billing customer to billing access under manageBillingCustomers (status customer only; a member subject is refused)'),
  ('billing_customer_becomes_member_v1(uuid,uuid,integer,uuid,boolean)',
   'makes a member of a billing customer, for whoever manages the customers and the members: the customer is its purpose, and a member gets the answer of an unknown record'),
  ('former_member_customer_facts_v1(uuid,uuid)',
   'answers whoever manages the customers and the members whether somebody who leaves is a customer, owes an invoice or has an order: the person who left is its purpose'),
  ('my_joined_records_v1(uuid)',
   'the caller''s own membership, by login, and the ids of the records that were joined into it: a customer-only subject among them is the caller themselves'),
  ('supplier_party_members_v1(uuid)',
   'who a supplier is among the members and customers, for who reads the suppliers; a customer is named only to who reads the customers, and a joined record by the one that stays'),
  ('records_join_preview_v1(uuid,uuid,uuid)',
   'shows two records side by side to whoever manages the customers and the members, each detail and amount by the rule it is read by elsewhere'),
  ('records_join_v1(uuid,uuid,uuid,text,uuid)',
   'joins two records for whoever manages the customers and the members, and answers with their ids and numbers of rows'),
  ('records_separate_v1(uuid,uuid,uuid)',
   'takes a joining back for whoever manages the customers and the members, and answers with the two ids'),
  ('former_member_stays_customer_v1(uuid,uuid,integer,uuid)',
   'keeps somebody who left as a customer, for whoever manages the customers and the members: the person who left is its purpose'),
  ('billing_party_save_v1(uuid,uuid,jsonb,integer,text)',
   'edits the billing identity of one billing customer under manageBillingCustomers (a customer, or a member who was one and whose record is kept: customer_record_kept; any other id answers as unknown)'),
  ('charges_without_bill_v1(uuid)',
   'joins the person of a charge to name whom it is of: a customer-only subject has no charges beside its bills, and one that had would be shown'),
  ('member_charge_month_v1(uuid,uuid,text)',
   'by one subject id, under a right over services: it answers with a month only, whoever the subject is'),
  ('member_emails(uuid)',
   'lists addresses through a join on auth.users by user_id: a customer-only subject has no login and no address here'),
  ('counter_receipt_draft_v1(uuid,uuid,uuid,integer,jsonb)',
   'checks that the financial subject a counter sale names is a member of this business, under the right to issue and the counter feature: a customer-only subject is a legitimate target (the sale is billed to it), and a sale that names none reads no row'),
  ('room_offer_v1(uuid,uuid)',
   'the caller''s own active member row, by login, then the room''s offer to it'),
  ('activate_co_owner(uuid)',
   'a community attribute of one subject id: refused for a customer-only row by members_customer_frozen (role, plan, door, limits) or by the grant-table triggers'),
  ('badge_pin_needs_review(uuid,uuid)',
   'joins the account badge pins through user_id: a customer-only subject has no login'),
  ('allocate_bank_line_v1(uuid,jsonb,text,uuid)',
   'names the customer a movement of the bank is recorded for, only in the refusal of another customer''s invoice and under the right to match payments (bank_import_actor): a customer-only subject is a legitimate payer'),
  ('bank_statement_lines_v1(uuid)',
   'names a payee through a profile join (user_id): a customer-only subject has no profile and appears unnamed'),
  ('calendar_items(uuid,timestamp with time zone,timestamp with time zone,text[],uuid)',
   'checks that one subject id exists in the business under the caller''s right to read its calendar; a customer-only subject has no calendar item'),
  ('can_manage_managed_profile(uuid)',
   'whether the caller manages the profile of one subject id: the caller''s own row by login, and the target by id'),
  ('clear_sample_data(uuid,uuid)',
   'deletes the sample batch''s own members'),
  ('create_invitation(uuid,boolean,text,text,uuid,boolean)',
   'a membership invitation for one subject id: the invitations table refuses one bound to a customer-only row (it would give it a login before the handover, B2)'),
  ('create_invoice(uuid,uuid,text,uuid,boolean,text,boolean,text,text,text)',
   'the issuer is the business owner or the issuing member, found by role and login; the subject is the billing target'),
  ('customer_statement_period_v1(uuid,uuid,date,date)',
   'by one subject id, under an explicit finance or customer right: a customer-only subject is a legitimate target, the seller bills it'),
  ('customer_statement_v1(uuid,uuid,date)',
   'by one subject id, under an explicit finance or customer right: a customer-only subject is a legitimate target, the seller bills it'),
  ('default_tariff_of(uuid)',
   'prices one subject id by its plan share; a customer-only subject has none'),
  ('document_site_for_member(uuid)',
   'by one subject id, under an explicit finance or customer right: a customer-only subject is a legitimate target, the seller bills it'),
  ('effective_payment_terms(uuid)',
   'by one subject id, under an explicit finance or customer right: a customer-only subject is a legitimate target, the seller bills it'),
  ('kiosk_devices_v1(uuid)',
   'lists or joins through a login (user_id or a profile): a customer-only subject has none, so it cannot appear'),
  ('list_all_workspaces()',
   'counts members whose status is active, and owners: a customer-only subject is neither'),
  ('managed_identity_of(uuid)',
   'reads the managed identity of one subject id under the right to manage the profile; a customer-only row has none'),
  ('message_history(text,uuid)',
   'lists or joins through a login (user_id or a profile): a customer-only subject has none, so it cannot appear'),
  ('move_payment_credit_v1(uuid,uuid,text,uuid)',
   'by one subject id, under an explicit finance or customer right: a customer-only subject is a legitimate target, the seller bills it'),
  ('my_conversation_flags()',
   'lists or joins through a login (user_id or a profile): a customer-only subject has none, so it cannot appear'),
  ('my_personal_workspace_refs_v1()',
   'the caller''s own memberships, by login'),
  ('my_workspace_inbox_v1(timestamp with time zone,text)',
   'lists or joins through a login (user_id or a profile): a customer-only subject has none, so it cannot appear'),
  ('posting_parties(uuid,uuid[])',
   'by one subject id, under an explicit finance or customer right: a customer-only subject is a legitimate target, the seller bills it'),
  ('preview_invoice(uuid,uuid,text)',
   'by one subject id, under an explicit finance or customer right: a customer-only subject is a legitimate target, the seller bills it'),
  ('preview_invoices_v1(uuid,text,uuid[])',
   'by the subject ids of one business, under viewFinances or issueInvoices: a customer-only subject is a legitimate target, the seller bills it'),
  ('rental_charges_open_v1(uuid,uuid)',
   'the customers'' billing under the billing right: a rental to be invoiced names who rents, by the name an invoice carries'),
  ('reconcile_workspace(uuid)',
   'integrity check: rows of another workspace; reads and changes nothing for a caller'),
  ('record_rights_request(uuid,uuid,text,text,timestamp with time zone)',
   'a personal-data rights request about one subject id: a customer is a person the business holds data on, so it is a legitimate target'),
  ('record_standalone_payment_v1(uuid,uuid,integer,text,text,date,uuid[],uuid)',
   'by one subject id, for oneself or under an explicit finance right: a customer-only subject is a legitimate target, the seller bills it'),
  ('request_subscription_change(uuid,integer,uuid)',
   'a community attribute of one subject id: refused for a customer-only row by members_customer_frozen (role, plan, door, limits) or by the grant-table triggers'),
  ('revoke_handover(uuid)',
   'revokes a managed-profile handover of one subject id; a customer-only row has none'),
  ('save_accounting_map_v1(uuid,text,text,text,text,text,uuid,date)',
   'by one subject id, under an explicit finance or customer right: a customer-only subject is a legitimate target, the seller bills it'),
  ('schedule_member_share_change(uuid,integer,date,uuid)',
   'a community attribute of one subject id: refused for a customer-only row by members_customer_frozen (role, plan, door, limits) or by the grant-table triggers'),
  ('session_desk_customers_v1(uuid)',
   'the customers of the classes, for whoever books for anyone, and a teacher''s own: a billing customer whom the business may book (session_bookable) from their first pass or booking on, by name'),
  ('session_book_for_client_v1(uuid,uuid,uuid,uuid,jsonb)',
   'books a client into a class, for whoever books for anyone: a billing customer whom the business may book (session_bookable) is its purpose, and the answer names them'),
  ('passes_ending_v1(uuid)',
   'the passes about to end, for whoever manages the services: a billing customer whom the business may book (session_bookable) holds one as a member does, and is named'),
  ('session_join_requests_v1(uuid,uuid,boolean)',
   'the requests to join a class: the caller''s own member row, and the name of each person whose request the caller decides (whoever books for anyone, or the practitioner of their own sessions where the business lets them) or sent; a customer booked by the staff is a legitimate person to ask for'),
  ('session_roster_v1(uuid,uuid)',
   'who waits for a place of a class, for whoever reads its roster (viewRoster) and never an assistant: a billing customer waits as a member does, and the desk has to know whom to call'),
  ('session_subscription_end_v1(uuid,uuid,uuid)',
   'the caller''s own subscription only: members are read for the caller''s own row, or the guest record keyed to their account (class_guest_of); anybody else''s is refused'),
  ('session_room_place_clashes_v1(uuid,uuid)',
   'under manageServices: the bookings that meet a class room''s planned classes, each booked person''s name, so the owner moves the booking or the class (#4719)'),
  ('set_managed_access(uuid,jsonb)',
   'the managed-profile handover of one subject id: refused for a customer-only row (its managed columns are frozen by members_customer_frozen)'),
  ('set_member_customer_capacity(uuid,text)',
   'by one subject id, under an explicit finance or customer right: a customer-only subject is a legitimate target, the seller bills it'),
  ('set_member_einvoice_address(uuid,text,text,text)',
   'by one subject id, under an explicit finance or customer right: a customer-only subject is a legitimate target, the seller bills it'),
  ('set_member_home_site(uuid,uuid)',
   'by one subject id, under an explicit finance or customer right: a customer-only subject is a legitimate target, the seller bills it'),
  ('set_member_kiosk(uuid,boolean)',
   'a community attribute of one subject id: refused for a customer-only row by members_customer_frozen (role, plan, door, limits) or by the grant-table triggers'),
  ('set_member_level_permission(uuid,boolean)',
   'a community attribute of one subject id: refused for a customer-only row by members_customer_frozen (role, plan, door, limits) or by the grant-table triggers'),
  ('set_member_reservation_limit(uuid,integer)',
   'a community attribute of one subject id: refused for a customer-only row by members_customer_frozen (role, plan, door, limits) or by the grant-table triggers'),
  ('set_member_simultaneous_limit(uuid,integer)',
   'a community attribute of one subject id: refused for a customer-only row by members_customer_frozen (role, plan, door, limits) or by the grant-table triggers'),
  ('set_member_vat_treatment(uuid,text,text)',
   'by one subject id, under an explicit finance or customer right: a customer-only subject is a legitimate target, the seller bills it'),
  ('set_room_rental_audience_v1(uuid,uuid,jsonb)',
   'checks that an audience entry is of this business; a customer-only subject is refused by the audience table''s trigger'),
  ('set_room_rental_fees_v1(uuid,uuid,jsonb)',
   'by one subject id, under an explicit finance or customer right: a customer-only subject is a legitimate target, the seller bills it'),
  ('set_tax_exemption_certificate(uuid,uuid,text,text,text,date,date,text)',
   'by one subject id, under an explicit finance or customer right: a customer-only subject is a legitimate target, the seller bills it'),
  ('space_host_roster(uuid)',
   'lists or joins through a login (user_id or a profile): a customer-only subject has none, so it cannot appear'),
  ('unchosen_plans_clear_v1(uuid,text,uuid[])',
   'checks that the people of a list the caller saw have no plan any more, under the right to manage members: returns counts; a customer-only subject has no plan and is never in the list'),
  ('update_managed_identity(uuid,jsonb)',
   'edits a managed identity: refused for a customer-only row (managed columns frozen, and managed_identities carries the refusal trigger); its billing identity is in billing_parties'),
  ('vies_check_subject(uuid,uuid,uuid)',
   'by one subject id, under an explicit finance or customer right: a customer-only subject is a legitimate target, the seller bills it'),
  ('look_people()',
   'for a visitor''s call alone, and nobody else: the ids of the people of made-up businesses the operator shows, a former one too, whose name stands on the records; a customer-only subject has no login'),
  ('operator_shown_businesses_v1()',
   'for the operator of the server alone: names the owner and the member whose sight a made-up business lends, one of each, by role and login'),
  ('workspace_owners(uuid)',
   'the owners, by role and login');

create function pg_temp.readers() returns table (sig text, tier text) language plpgsql stable as $f$
declare
  r record;
  v_read constant text := '(?:\m(?:from|join)\s+|,\s*)(?:"?public"?\s*\.\s*)?"?members"?\M'
    || '(?:\s+(?:as\s+)?(?!(?:where|on|join|left|right|inner|cross|full|using|for|order|group|limit|union|set|returning|natural|select|and|or|having|offset|window|values)\M)([a-z_][a-z0-9_]*))?';
  v_aliases text[];
  v_reads int;
  v_qual text;
  v_own int;
  v_gated int;
begin
  for r in
    select p.oid::regprocedure::text as signature, p.prosrc,
           has_function_privilege('authenticated', p.oid, 'execute')
             or has_function_privilege('anon', p.oid, 'execute') as client
      from pg_proc p join pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public' and p.prosecdef and p.prorettype <> 'trigger'::regtype
       and (p.prosrc ~* v_read
            or (p.prosrc ~* '\mpersonal_export_tables\M'
                and exists (select 1 from public.personal_export_tables e where e.table_name = 'members')))
     order by 1
  loop
    -- every read of members, with the alias it is given (an empty one when it has none)
    select coalesce(array_agg(coalesce(m[1], '')), '{}'), count(*)
      into v_aliases, v_reads
      from regexp_matches(r.prosrc, v_read, 'gi') m;
    -- a predicate counts only when it is about THE members row: qualified by one of those
    -- aliases, or unqualified where a read has none
    v_qual := '(?:' || coalesce((select string_agg('\m' || a || '\.', '|') from unnest(v_aliases) a where a <> ''), '(?!)')
              || case when '' = any (v_aliases) then '|(?<![\w.])' else '' end || ')';
    select count(*) into v_own from regexp_matches(r.prosrc,
      v_qual || 'user_id\s*=\s*(auth\.uid\(\)|\(\s*select auth\.uid\(\)\s*\))', 'gi');
    select count(*) into v_gated from regexp_matches(r.prosrc,
      v_qual || 'status\s*(=|in)\s*\(?\s*''(active|paused|pending)''', 'gi');
    -- #4352: a function that reads personal_export_tables (export_my_data) reads each table its rows name by dynamic
    -- SQL the text scan cannot see; a row naming members is a read, own only when it is the account's user_id
    if r.prosrc ~* '\mpersonal_export_tables\M' then
      v_reads := v_reads + (select count(*) from public.personal_export_tables e where e.table_name = 'members');
      v_own := v_own + (select count(*) from public.personal_export_tables e
                         where e.table_name = 'members' and e.person_column = 'user_id' and e.scope like 'account%');
    end if;
    sig := r.signature;
    tier := case when not r.client then 'service'
                 when v_own >= v_reads then 'own row'
                 when v_gated >= v_reads then 'status gate'
                 else 'unplaced' end;
    return next;
  end loop;
end
$f$;

select is((select coalesce(string_agg(r.sig, ', ' order by r.sig), '') from pg_temp.readers() r
            where r.tier = 'unplaced' and r.sig not in (select sig from listed)), '',
  'every server function that reads members is placed by a rule or listed with its reason');
select is((select coalesce(string_agg(l.sig || ' (' || coalesce(r.tier, 'gone') || ')', ', ' order by l.sig), '')
             from listed l left join pg_temp.readers() r on r.sig = l.sig
            where r.sig is null or r.tier <> 'unplaced'), '',
  'every listed function exists and is still placed by no rule: a placed one leaves the list');
select is((select coalesce(string_agg(l.sig, ', ' order by l.sig), '') from listed l
            where l.reason like 'callable by the service role only%'
              and has_function_privilege('authenticated', l.sig::regprocedure, 'execute')), '',
  'nothing is listed as service-only that a client may call');

create function public.zz_fixture_member_reader(p_ws uuid) returns bigint language sql stable as
  $f$ select count(*) from "members" m where m.workspace_id = p_ws $f$;
alter function public.zz_fixture_member_reader(uuid) security definer;
grant execute on function public.zz_fixture_member_reader(uuid) to authenticated;
create function public.zz_fixture_member_gated(p_ws uuid) returns bigint language sql stable security definer as
  $f$ select count(*) from public.members m where m.workspace_id = p_ws and m.status = 'active' $f$;
grant execute on function public.zz_fixture_member_gated(uuid) to authenticated;
create function public.zz_fixture_member_own(p_ws uuid) returns bigint language sql stable security definer as
  $f$ select count(*) from public.members m where m.workspace_id = p_ws and m.user_id = auth.uid() $f$;
grant execute on function public.zz_fixture_member_own(uuid) to authenticated;
select is((select string_agg(r.sig || ':' || r.tier, ', ' order by r.sig) from pg_temp.readers() r where r.sig like 'zz_fixture_member_%'),
  'zz_fixture_member_gated(uuid):status gate, zz_fixture_member_own(uuid):own row, zz_fixture_member_reader(uuid):unplaced',
  'a reader is found whatever its name''s form and however it became definer; each rule is seen in its source');
select ok((select count(*) from pg_temp.readers() where tier = 'service') > 50, 'the service-only readers are read');
select ok((select count(*) from pg_temp.readers() where tier in ('own row', 'status gate')) > 100, 'the own-row and status-gated readers are read');
select ok((select count(*) from listed) = 127, 'the list holds 127 reasoned exceptions');

select * from finish();
rollback;
