-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Somebody who left as a member stays a customer on the same record (1433): invoice, order, room, contact and payment method
-- are taken for them again, on the number and the statement of before; a desk, a class as a member, a door, a badge, a role
-- and a login are not. Archived, erased, refused as an applicant, of another business or asked for by somebody without both
-- rights: each is refused beside one who is taken. A leaving a validator decides holds the choice until it is decided.
begin;
select plan(96);

create function pg_temp.u(n int) returns uuid language sql as $$
  select ('00000000-0000-4000-8000-00001433' || lpad(n::text, 4, '0'))::uuid;
$$;
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'former-' || n || '@example.test', '', now(), now(), now() from generate_series(1, 12) n;
-- 1 the owner, 2 who manages the customers only, 3 who manages the members only, 4 the owner of the other business
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, role_permissions, feature_flags,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address)
select pg_temp.u(w.id), w.name, 'FR', 'EUR', 'Europe/Paris', pg_temp.u(w.owner), '{"member": ["makeReservations"]}',
       '{"invoicing": true, "standaloneInvoicing": true, "placeBooking": true, "billingCustomers": true, "spaceRental": true, "managedProfiles": true, "salesOrders": true, "customRoles": true, "moneyTab": true, "bankImport": true}',
       'vat_registered', 'FR40303265045', '30326504500014', '4 avenue de Castelnau', 'Pézenas', '34120',
       '4 avenue de Castelnau, 34120 Pézenas'
  from (values (101, 'Former members', 1), (102, 'Other', 4)) w(id, name, owner);
update public.workspaces set vat_regime_confirmed_at = now(),
       booking_rules = coalesce(booking_rules, '{}') || '{"advance_horizon_days": 3650, "open_weekdays": [1, 2, 3, 4, 5, 6, 7], "work_start_minutes": 0, "work_end_minutes": 1440}'
 where id in (pg_temp.u(101), pg_temp.u(102));
delete from public.validation_policies where workspace_id in (pg_temp.u(101), pg_temp.u(102));
insert into public.vat_rates (workspace_id, label, percent, category, is_default, active, valid_from)
select pg_temp.u(w), 'Normal 20 %', 20, 'S', true, true, '2000-01-01' from unnest(array[101, 102]) w
on conflict do nothing;
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active', '2026-01-01'),
  (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, false, 'active', '2026-01-01'),
  (pg_temp.u(204), pg_temp.u(102), pg_temp.u(4), true, true, 'active', '2026-01-01');
do $$ declare r uuid; begin
  insert into public.workspace_roles (workspace_id, key, permissions)
  values (pg_temp.u(101), 'customers', array['manageBillingCustomers']) returning id into r;
  insert into public.workspace_role_members (workspace_id, role_id, member_id) values (pg_temp.u(101), r, pg_temp.u(202));
  insert into public.workspace_roles (id, workspace_id, key, permissions)
  values (pg_temp.u(501), pg_temp.u(101), 'people', array['manageMembers']) returning id into r;
  insert into public.workspace_role_members (workspace_id, role_id, member_id) values (pg_temp.u(101), r, pg_temp.u(203));
end $$;
update public.profiles p set first_name = x.first, last_name = x.last, email = x.first || '@example.test',
       street = '2 rue Y', city = 'Pézenas', postal_code = '34120', country_code = 'FR'
  from (values (5, 'Anna', 'Partie'), (6, 'Bo', 'Stays'), (7, 'Cleo', 'Erased'), (8, 'Dan', 'Refused'), (9, 'Eve', 'Elsewhere'),
               (10, 'Finn', 'Decided'), (11, 'Gil', 'Before'), (12, 'Ivo', 'Returns')) x(n, first, last)
 where p.id = pg_temp.u(x.n);
-- 211 Anna who leaves; 212 Bo who left and was never made a customer; 213 Cleo who has her data erased; 214 Dan whose
-- request to join is refused; 215 Eve of the other business; 216 Finn whose leaving a validator decides; 217 Gil, a
-- customer before he was a member, who has his data erased; 218 a managed profile without an account; 219 Ivo, a customer
-- before, who has his data erased and comes back; 220 a customer who becomes a member
insert into public.members (id, workspace_id, user_id, status, member_number, customer_capacity, joined_at)
select pg_temp.u(m.id), pg_temp.u(m.ws), pg_temp.u(m.usr), m.status, 'M-' || m.id, 'consumer', now() - interval '3 months'
  from (values (211, 101, 5, 'active'), (212, 101, 6, 'active'), (213, 101, 7, 'active'), (214, 101, 8, 'pending'),
               (215, 102, 9, 'active'), (216, 101, 10, 'active'), (217, 101, 11, 'active'), (219, 101, 12, 'active')) m(id, ws, usr, status);
insert into public.members (id, workspace_id, user_id, status, origin, managed_by, managed_name, member_number, joined_at)
values (pg_temp.u(218), pg_temp.u(101), null, 'active', 'delegated', pg_temp.u(1), 'Hana Kept', 'M-218', now() - interval '3 months');
insert into public.managed_identities (member_id, workspace_id, identity)
values (pg_temp.u(218), pg_temp.u(101), '{"first_name": "Hana", "last_name": "Kept", "email": "hana@example.test"}');
insert into public.billing_parties (member_id, workspace_id, first_name, last_name) values (pg_temp.u(217), pg_temp.u(101), 'Gil', 'Before'), (pg_temp.u(219), pg_temp.u(101), 'Ivo', 'Returns');
insert into public.members (id, workspace_id, user_id, status, origin, subscription_pct, overage_policy, customer_capacity, member_number)
values (pg_temp.u(220), pg_temp.u(101), null, 'customer', 'delegated', 0, 'blocked', 'consumer', 'C-220');
insert into public.billing_parties (member_id, workspace_id, first_name, last_name) values (pg_temp.u(220), pg_temp.u(101), 'Jo', 'Keeps');
insert into public.sites (workspace_id, name, is_default) values (pg_temp.u(101), 'Main', true);
insert into public.levels (id, workspace_id, name, bookable_as_whole) values (pg_temp.u(301), pg_temp.u(101), 'Rez', true);
insert into public.offices (id, workspace_id, level_id, name, x, y, w, h) values
  (pg_temp.u(311), pg_temp.u(101), pg_temp.u(301), 'Hall', 0, 0, 10, 10);
insert into public.desks (id, workspace_id, office_id, x, y, w, h) values (pg_temp.u(321), pg_temp.u(101), pg_temp.u(311), 0, 0, 2, 2);
insert into public.seats (id, workspace_id, desk_id, x, y) values (pg_temp.u(331), pg_temp.u(101), pg_temp.u(321), 0, 0);

-- as person n: the text of a scalar, or ERR with the code and the detail
create function pg_temp.q(n int, p_sql text) returns text language plpgsql as $f$
declare v text; v_detail text;
begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(n), 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  execute p_sql into v;
  execute 'reset role';
  return coalesce(v, 'null');
exception when others then
  get stacked diagnostics v_detail = pg_exception_detail;
  execute 'reset role';
  return 'ERR ' || sqlstate || ' ' || coalesce(nullif(v_detail, ''), sqlerrm);
end $f$;
-- member n kept as a customer by person [p_by], over the revision the person read
create function pg_temp.keep(p_by int, n int, p_revision int, p_req int, p_ws int default 101) returns text language sql as $$
  select pg_temp.q(p_by, format('select public.former_member_stays_customer_v1(%L, %L, %L, %L)::text',
    pg_temp.u(p_ws), pg_temp.u(n), p_revision, pg_temp.u(p_req)));
$$;
create function pg_temp.leave(n int) returns text language sql as $$
  select pg_temp.q(1, format('select public.request_member_status_change(%L, %L)::text', pg_temp.u(n), 'exited'));
$$;
-- an invoice of 100.00 before VAT, written by the owner: 'issued', or the refusal
create function pg_temp.bill(n int, p_req int) returns text language plpgsql as $f$
declare v text;
begin
  v := pg_temp.q(1, format('select public.save_standalone_invoice_draft_v1(%L, null, null, %L, %L, %L, %L, %L, %L::jsonb)::text',
    pg_temp.u(101), pg_temp.u(n), public.workspace_today(pg_temp.u(101)), public.workspace_today(pg_temp.u(101)) + 30, '', '',
    '[{"description": "Consulting", "quantity": "1", "unit_price": "100", "basis": "net", "supply": "general", "base_quantity": "1", "unit": {"code": "hour", "label": "h", "un_ece_code": "HUR"}}]'));
  if v like 'ERR%' then return v; end if;
  v := pg_temp.q(1, format('select public.issue_standalone_invoice_v1(%L, %L, 1, %L)::text', pg_temp.u(101), v::jsonb ->> 'draft_id', pg_temp.u(p_req)));
  return case when v like 'ERR%' then v else 'issued' end;
end $f$;
-- the row of member n in the list of the customers, or null
create function pg_temp.listed(n int) returns jsonb language sql as $$
  select e from jsonb_array_elements(pg_temp.q(1, format('select public.billing_customers_v1(%L)::text', pg_temp.u(101)))::jsonb) e
   where e ->> 'subject_id' = pg_temp.u(n)::text;
$$;
create function pg_temp.order(n int) returns text language sql as $$
  select pg_temp.q(1, format('select public.save_customer_order_draft_v1(%L, null, null, %L, %L, %L, '''', '''', %L)::text',
    pg_temp.u(101), pg_temp.u(n), public.workspace_today(pg_temp.u(101)), public.workspace_today(pg_temp.u(101)) + 9,
    '[{"description": "Chair", "quantity": "2", "unit_price": "80", "basis": "net", "supply": "general", "base_quantity": "1", "unit": {"code": "hour", "label": "h", "un_ece_code": "HUR"}}]'));
$$;
create function pg_temp.facts(p_by int, n int) returns text language sql as $$
  select pg_temp.q(p_by, format('select public.former_member_customer_facts_v1(%L, %L)::text', pg_temp.u(101), pg_temp.u(n)));
$$;
create function pg_temp.status(n int) returns text language sql as $$ select status from public.members where id = pg_temp.u(n) $$;
-- an invitation to the invoices of member n: its code
create function pg_temp.code(n int, p_req int) returns text language sql as $$
  select pg_temp.q(1, format('select public.billing_access_invite_v1(%L, %L, %L)::text', pg_temp.u(101), pg_temp.u(n), pg_temp.u(p_req)))::jsonb ->> 'code';
$$;
create function pg_temp.accept(p_by int, p_code text) returns text language sql as $$
  select pg_temp.q(p_by, format('select public.billing_access_accept_v1(%L)::text', p_code));
$$;
create function pg_temp.live(n int) returns bigint language sql as $$
  select count(*) from public.billing_access_grants where financial_subject_id = pg_temp.u(n) and revoked_at is null;
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;
do $do$ begin perform pg_temp.q(1, format('select public.set_price_rule_lines_v1(%L, %L, %L, %L::jsonb)::text', pg_temp.u(101), 'office', pg_temp.u(311), '[{"unit":"hour","price_minor":2400}]')); end $do$;

-- ── before the leaving ──
select is(pg_temp.bill(211, 900), 'issued', 'a member is invoiced');
select is((pg_temp.facts(1, 211)::jsonb) - 'left_on', '{"state": "none", "revision": 0, "open_invoice": true, "running_order": false, "possible": true}'::jsonb,
  'the step of leaving learns that an invoice is open');
select is((pg_temp.facts(1, 212)::jsonb) ->> 'open_invoice', 'false', 'and that none is, for somebody who owes nothing');
select is(left(pg_temp.keep(1, 211, 0, 901), 9), 'ERR DKU20', 'somebody who is still a member is not made a former one');

-- ── the leaving ──
update public.members set subscription_pct = 50 where id = pg_temp.u(211);
do $do$ begin perform pg_temp.leave(212); end $do$;
select is(pg_temp.leave(211)::jsonb ->> 'pending', 'false', 'Anna leaves');
select is(left(pg_temp.bill(211, 902), 9), 'ERR DKI01', 'and is not invoiced while nobody said that she stays a customer');
select is(pg_temp.listed(211), null, 'nor is she in the list of the customers');
select is(left(pg_temp.keep(2, 211, 0, 903), 9), 'ERR DKN01', 'the right to manage customers alone does not keep her');
select is(left(pg_temp.keep(3, 211, 0, 903), 9), 'ERR DKN01', 'nor does the right to manage members alone');
select is(left(pg_temp.keep(4, 211, 0, 903), 9), 'ERR DKN01', 'nor does the owner of another business');
select is(left(pg_temp.facts(2, 211), 9), 'ERR DKN01', 'who may not keep her learns nothing about her invoices');
select is(left(pg_temp.keep(1, 211, 3, 904), 9), 'ERR DKU05', 'a revision nobody read is refused');
select is(pg_temp.keep(1, 211, 0, 905)::jsonb - 'replayed', jsonb_build_object('subject_id', pg_temp.u(211), 'revision', 1, 'waits', false),
  'the owner keeps her as a customer');
select is(pg_temp.keep(1, 211, 0, 905)::jsonb ->> 'replayed', 'true', 'the same request again answers what it answered');
select is(left(pg_temp.keep(1, 212, 0, 905), 9), 'ERR DKG30', 'and holds no other person');
select is((select count(*) from public.billing_parties where member_id = pg_temp.u(211)), 1::bigint, 'there is one record');
select is((select first_name || ' ' || last_name || ', ' || street || ', ' || city || ', ' || email from public.billing_parties where member_id = pg_temp.u(211)),
  'Anna Partie, 2 rue Y, Pézenas, Anna@example.test', 'filled with what the business knew');
select is(pg_temp.status(211), 'exited', 'the membership stays ended');

-- ── a customer like any other ──
select is(pg_temp.bill(211, 906), 'issued', 'a member who left is invoiced on the same record');
select is((select count(*) from public.invoices where member_id = pg_temp.u(211) and workspace_id = pg_temp.u(101)), 2::bigint,
  'the invoices of before and after leaving stand on it');
select is(pg_temp.q(1, format('select public.customer_statement_v1(%L, %L, %L)::text', pg_temp.u(101), pg_temp.u(211), public.workspace_today(pg_temp.u(101))))
  like '%24000%', true, 'and one statement names what is open of both');
select isnt(pg_temp.order(211), null, 'an order is written for her');
select unalike(pg_temp.order(211), 'ERR%', 'and is not refused');
select alike(pg_temp.order(212), 'ERR DKI01%', 'while who only left gets none');
select unalike(pg_temp.q(1, format('select public.set_customer_payment_method_v1(%L, %L, %L)::text', pg_temp.u(101), pg_temp.u(211), 'bank_transfer')), 'ERR%',
  'a payment method is kept for her');
select unalike(pg_temp.q(1, format('select public.customer_contact_save_v1(%L, %L, %L::jsonb)::text', pg_temp.u(101), pg_temp.u(907),
  jsonb_build_object('subject_id', pg_temp.u(211), 'name', 'Ida Contact'))), 'ERR%', 'a contact is kept for her');
select unalike(pg_temp.q(1, format('select public.save_customer_address_v1(%L, null, %L, %L::jsonb)::text', pg_temp.u(101), pg_temp.u(211), '{}')), 'ERR DKU04%',
  'a delivery address asks for its fields, not whether she is a customer');
select unalike(pg_temp.q(1, format('select public.billing_party_save_v1(%L, %L, %L::jsonb, 1)::text', pg_temp.u(101), pg_temp.u(211), '{"phone": "0467000000"}')), 'ERR%',
  'her record is changed like that of any customer');
select is((pg_temp.listed(211) ->> 'former_member') || ' ' || (pg_temp.listed(211) ->> 'left_on') || ' ' || (pg_temp.listed(211) ->> 'customer_only'),
  'true ' || public.workspace_today(pg_temp.u(101)) || ' false', 'the list says until when she was a member');
select is(public.session_room_hire_customer_ok(pg_temp.u(101), pg_temp.u(211)), true, 'a room is hired to her');
select lives_ok(format('select public.space_rental_put(%L, %L, %L, %L, now() + interval ''2 days'', now() + interval ''2 days 2 hours'', %L)',
  pg_temp.u(101), pg_temp.u(211), 'office', pg_temp.u(311), 'hour'), 'and a rental is written for her');
select throws_ok(format('select public.space_rental_customer_check(%L, %L)', pg_temp.u(101), pg_temp.u(212)), 'DKK39', null,
  'who only left hires none');

insert into public.ledger_entries (id, workspace_id, member_id, kind, category, amount_cents, description, period, occurred_on, allocation_mode)
values (pg_temp.u(801), pg_temp.u(101), pg_temp.u(203), 'credit', 'payment', 5000, 'Bank transfer', '2026-01', public.workspace_today(pg_temp.u(101)), 'explicit');
create function pg_temp.move(n int, p_req int) returns text language sql as $$
  select pg_temp.q(1, format('select public.move_payment_credit_v1(%L, %L, %L, %L)::text', pg_temp.u(801), pg_temp.u(n), 'hers', pg_temp.u(p_req)));
$$;
select alike(pg_temp.move(212, 802), 'ERR 22023 %', 'a payment is not moved to somebody who only left');
select unalike(pg_temp.move(211, 803), 'ERR%', 'and is moved to the customer who left');
insert into public.bank_statements (id, workspace_id, format, account, currency, source_sha256, period_from, period_to)
values (pg_temp.u(821), pg_temp.u(101), 'camt053', 'FR76', 'EUR', repeat('a', 64), '2026-01-01', '2026-01-31');
insert into public.bank_statement_lines (id, workspace_id, statement_id, account, position, booking_date, value_date, amount_cents, currency, line_hash)
select pg_temp.u(822), pg_temp.u(101), pg_temp.u(821), 'FR76', 1, public.workspace_today(pg_temp.u(101)), public.workspace_today(pg_temp.u(101)), 700, 'EUR', repeat('b', 64);
create function pg_temp.take(n int, p_req int) returns text language sql as $$
  select pg_temp.q(1, format('select public.take_bank_line_payment_v1(%L, %L, %L)::text', pg_temp.u(822), pg_temp.u(n), pg_temp.u(p_req)));
$$;
select alike(pg_temp.take(212, 823), 'ERR DKB02%', 'money from the bank is not taken for somebody who only left');
select unalike(pg_temp.take(211, 824), 'ERR%', 'and is taken for the customer who left');
insert into public.suppliers (id, workspace_id, supplier_number, name) values (pg_temp.u(811), pg_temp.u(101), '1', 'Anna Design');
create function pg_temp.supplier(n int) returns text language sql as $$
  select pg_temp.q(1, format('select public.supplier_party_link_v1(%L, %L)::text', pg_temp.u(811), pg_temp.u(n)));
$$;
select alike(pg_temp.supplier(212), 'ERR DKU08%', 'a supplier is not linked to somebody who only left');
select is(pg_temp.supplier(211)::jsonb ->> 'changed', 'true', 'and is linked to the customer who left');
select is(pg_temp.q(1, format('select public.supplier_party_members_v1(%L)::text', pg_temp.u(101)))::jsonb #>> '{0,member}', pg_temp.u(211)::text, 'whom the page of the supplier names');

-- ── nothing of the membership ──
select alike(pg_temp.q(5, format('select public.create_reservation(%L, %L, null, now() + interval ''3 days'', now() + interval ''3 days 1 hour'')::text', pg_temp.u(101), pg_temp.u(331))),
  'ERR%', 'she books no desk herself');
select alike(pg_temp.q(1, format('select public.admin_create_reservation_for(%L, %L, %L, now() + interval ''3 days'', now() + interval ''3 days 1 hour'')::text',
  pg_temp.u(101), pg_temp.u(211), pg_temp.u(331))), 'ERR%', 'nor does anybody book one for her');
select is(public.session_bookable(pg_temp.u(101), pg_temp.u(211)), false, 'nor has she a place in a class as a member');
select alike(pg_temp.q(1, format('select public.issue_member_badge(%L, %L, %L)::text', pg_temp.u(101), pg_temp.u(211), 'x')), 'ERR%', 'nor a badge');
select alike(pg_temp.q(1, format('select public.set_member_kiosk(%L, true)::text', pg_temp.u(211))), 'ERR%', 'nor is her record a door');
select alike(pg_temp.q(1, format('select public.assign_workspace_role(%L, %L, true)::text', pg_temp.u(211), pg_temp.u(501))), 'ERR%', 'nor a role');
select is(pg_temp.q(5, format('select count(*)::text from public.offices where workspace_id = %L', pg_temp.u(101))), '0', 'nor does she see the business');
select alike(pg_temp.q(1, format('select public.request_subscription_change(%L, 100)::text', pg_temp.u(211))), 'ERR%', 'nor a plan');

select alike(pg_temp.q(1, format('select public.create_invitation(%L, false, %L, %L, %L)::text', pg_temp.u(101), '', '', pg_temp.u(211))), 'ERR%', 'nor an invitation with a login');
create temp table paid as select pg_temp.q(5, 'select public.my_finance_overview_v2()::text')::jsonb as o;
select is((select jsonb_array_length(o -> 'invoices') from paid), 2, 'she reads her own invoices of before and after');
select is((select string_agg(distinct e ->> 'claim_payment_state', ',') from paid, jsonb_array_elements(o -> 'invoices') e), 'unavailable', 'a membership that ended pays nothing by itself');
create temp table invited as select pg_temp.q(1, format('select public.billing_access_invite_v1(%L, %L, %L)::text', pg_temp.u(101), pg_temp.u(211), pg_temp.u(825)))::jsonb as e;
select unalike(pg_temp.q(5, format('select public.billing_access_accept_v1(%L)::text', (select e ->> 'code' from invited))), 'ERR%', 'she takes the access to the invoices that any customer is given');
select is(pg_temp.q(5, $q$select count(*)::text from jsonb_array_elements(public.my_finance_overview_v2() -> 'invoices') e where e ->> 'claim_payment_state' = 'unavailable'$q$), '0',
  'the access of a customer to the invoices does');

-- ── archived like any customer ──
select is(pg_temp.q(1, format('select public.billing_customer_archive_v1(%L, %L, true, 2)::text', pg_temp.u(101), pg_temp.u(211)))::jsonb ->> 'archived', 'true',
  'she is archived like any customer');
select alike(pg_temp.bill(211, 910), 'ERR DKI01%', 'an archived one is invoiced no more');
select is(pg_temp.facts(1, 211)::jsonb ->> 'state', 'archived', 'her page says that her record is archived');
select is(pg_temp.keep(1, 211, 3, 911)::jsonb ->> 'revision', '4', 'and the same record is brought back');
select is((select phone from public.billing_parties where member_id = pg_temp.u(211) and archived_at is null), '0467000000', 'as it was written');

-- ── back as a member, and gone again ──
create temp table open_code as select pg_temp.code(211, 960) as c;
select is(pg_temp.live(211), 2::bigint, 'she holds an access to the invoices, and a code nobody took');
select is(pg_temp.q(1, format('select public.request_member_status_change(%L, %L)::text', pg_temp.u(211), 'active'))::jsonb ->> 'pending', 'false', 'she comes back');
select is(pg_temp.status(211) || ' ' || (select count(*) from public.members where workspace_id = pg_temp.u(101) and user_id = pg_temp.u(5)), 'active 1', 'as a member on the same row');
select is((select revision from public.billing_parties where member_id = pg_temp.u(211) and archived_at is null), 4, 'with the billing record untouched');
select is(pg_temp.leave(211)::jsonb ->> 'pending', 'false', 'she leaves a second time');
select is(pg_temp.bill(211, 912), 'issued', 'and is a customer still');
select is(pg_temp.keep(1, 211, 4, 913)::jsonb ->> 'revision', '4', 'keeping her once more changes nothing');

select is(pg_temp.live(211), 0::bigint, 'the return ended the access and the open code');
select is((select string_agg(distinct revoke_reason || ' ' || (revoked_by_user_id = pg_temp.u(1)), ',') from public.billing_access_grants where financial_subject_id = pg_temp.u(211)),
  'became a member again true', 'and says why and by whom');
select alike(pg_temp.accept(6, (select c from open_code)), 'ERR%', 'the code gives nothing any more');
-- the way in for a customer asks, and keeps what it was told to keep
create temp table codes as select pg_temp.code(220, 961) as one, pg_temp.code(220, 962) as two;
do $do$ begin perform pg_temp.accept(6, (select one from codes)); end $do$;
select unalike(pg_temp.q(1, format('select public.billing_customer_becomes_member_v1(%L, %L, 1, %L, true)::text', pg_temp.u(101), pg_temp.u(220), pg_temp.u(963))), 'ERR%',
  'a customer becomes a member and the access stays');
select is(pg_temp.status(220) || ' ' || pg_temp.live(220), 'active 2', 'the access that was taken and the open code alike');
select unalike(pg_temp.accept(8, (select two from codes)), 'ERR%', 'and the code is taken afterwards');

-- ── who is never made one ──
insert into public.billing_access_grants (workspace_id, financial_subject_id, request_id, inviter_user_id) values (pg_temp.u(101), pg_temp.u(219), pg_temp.u(965), pg_temp.u(1));
do $do$ begin perform pg_temp.q(12, format('select public.erase_my_membership(%L)::text', pg_temp.u(101))); end $do$;
select is((select first_name || ' ' || revision || ' ' || (archived_at is not null) from public.billing_parties where member_id = pg_temp.u(219)), 'Ivo 2 true',
  'an erased membership archives its billing record and deletes nothing from it');
select is(pg_temp.live(219), 0::bigint, 'and ends the access to its invoices');
do $do$ begin perform pg_temp.q(7, format('select public.erase_my_membership(%L)::text', pg_temp.u(101))); end $do$;
do $do$ begin perform pg_temp.q(11, format('select public.erase_my_membership(%L)::text', pg_temp.u(101))); end $do$;
update public.members set status = 'exited' where id = pg_temp.u(214);
update public.members set status = 'exited' where id = pg_temp.u(215);
select is(pg_temp.status(213) || ' ' || left(pg_temp.keep(1, 213, 0, 920), 9), 'exited ERR DKU21', 'whoever had their data erased is not made a customer');
select is(pg_temp.status(217) || ' ' || coalesce(pg_temp.listed(217)::text, 'not listed') || ' ' || left(pg_temp.bill(217, 921), 9), 'exited not listed ERR DKI01',
  'nor offered as one, although they were a customer before');
select is(left(pg_temp.keep(1, 214, 0, 922), 9), 'ERR DKU04', 'an applicant who was refused never was a member');
select is(left(pg_temp.keep(1, 215, 0, 923), 9), 'ERR DKU04', 'a person of another business is unknown here');

-- Gil asks to come back and is refused: the erasure stands, also with a billing record that was not archived with it
-- (one transaction has one time, so the erasure is dated back; its history is guarded, which is lifted for this row of the test alone)
alter table public.client_record_disposals disable trigger user;
update public.client_record_disposals set disposed_at = disposed_at - interval '1 day' where member_id in (pg_temp.u(217), pg_temp.u(219));
alter table public.client_record_disposals enable trigger user;
update public.billing_parties set archived_at = null where member_id = pg_temp.u(217);
do $do$ begin perform public.member_return_as_new(pg_temp.u(217)); end $do$;
select is(pg_temp.status(217), 'pending', 'an erased person asks to come back');
update public.members set status = 'exited' where id = pg_temp.u(217);
select is(coalesce(pg_temp.listed(217)::text, 'not listed') || ' ' || public.billing_customer_ok(pg_temp.u(101), pg_temp.u(217)), 'not listed false', 'refused, they are erased as before');
select is(left(pg_temp.keep(1, 217, (select revision from public.billing_parties where member_id = pg_temp.u(217)), 966), 9), 'ERR DKU21', 'and are not made a customer');
-- Ivo comes back, is a member, and leaves without erasing: that leaving counts, and nobody chose him as a customer yet
do $do$ begin perform pg_temp.q(1, format('select public.request_member_status_change(%L, %L)::text', pg_temp.u(219), 'active')); end $do$;
select is(pg_temp.status(219), 'active', 'an erased person comes back as a member');
do $do$ begin perform pg_temp.leave(219); end $do$;
select is(pg_temp.status(219) || ' ' || public.billing_customer_ok(pg_temp.u(101), pg_temp.u(219)) || ' ' || (pg_temp.listed(219) ->> 'archived'), 'exited false true',
  'and leaves: the record of before the erasure makes nobody a customer');
select is(pg_temp.keep(1, 219, 2, 967)::jsonb ->> 'revision', '3', 'until somebody chooses it');
-- asking to come back takes nothing from the business: until it is decided he is the customer he was
do $do$ begin perform public.member_return_as_new(pg_temp.u(219)); end $do$;
select is(pg_temp.status(219) || ' ' || pg_temp.bill(219, 968), 'pending issued', 'who asks to come back is invoiced while the request waits');
update public.members set status = 'exited' where id = pg_temp.u(219);
select is(pg_temp.bill(219, 969), 'issued', 'and is a customer still when the request is refused');

-- ── a leaving that a validator decides ──
insert into public.validation_policies (workspace_id, event_type, required_count, admins_may_validate)
values (pg_temp.u(101), 'member_status_change', 1, true);
create temp table ask as select pg_temp.q(3, format('select public.request_member_status_change(%L, %L)::text', pg_temp.u(216), 'exited'))::jsonb as e;
select is(pg_temp.status(216) || ' ' || (select e ->> 'pending' from ask), 'active true', 'the leaving waits for its decision');
select is(pg_temp.keep(1, 216, 0, 930)::jsonb ->> 'waits', 'true', 'and the choice waits with it');
select is((select count(*) from public.billing_parties where member_id = pg_temp.u(216)), 0::bigint, 'nothing is written before the decision');
do $do$ begin perform pg_temp.q(1, format('select public.respond_to_event(%L, true)::text', (select e ->> 'event_id' from ask))); end $do$;
select is(pg_temp.status(216) || ' ' || pg_temp.bill(216, 931), 'exited issued', 'with the decision he has left and is a customer');

-- a leaving that is refused drops the choice
create temp table again as select pg_temp.q(3, format('select public.request_member_status_change(%L, %L)::text', pg_temp.u(202), 'exited'))::jsonb as e;
select is(pg_temp.keep(1, 202, 0, 932)::jsonb ->> 'waits', 'true', 'a second leaving waits with its choice');
do $do$ begin perform pg_temp.q(1, format('select public.respond_to_event(%L, false)::text', (select e ->> 'event_id' from again))); end $do$;
select is(pg_temp.status(202) || ' ' || (select count(*) from public.billing_parties where member_id = pg_temp.u(202)), 'active 0', 'refused, it leaves a member and no billing record');

-- ── a profile without an account ──
do $do$ begin perform pg_temp.q(1, format('select public.request_member_status_change(%L, %L)::text', pg_temp.u(218), 'exited')); end $do$;
update public.members set status = 'exited' where id = pg_temp.u(218) and status <> 'exited';
select is(pg_temp.keep(1, 218, 0, 940)::jsonb ->> 'waits', 'false', 'a managed profile stays a customer too');
select is((select first_name || ' ' || last_name from public.billing_parties where member_id = pg_temp.u(218)), 'Hana Kept',
  'with the name written for it');
select alike(pg_temp.q(1, format('select public.create_invitation(%L, false, %L, %L, %L)::text', pg_temp.u(101), '', '', pg_temp.u(218))), 'ERR%',
  'and no invitation gives it a login');
select unalike(pg_temp.q(1, format('select public.billing_access_invite_v1(%L, %L, %L)::text', pg_temp.u(101), pg_temp.u(218), pg_temp.u(941))), 'ERR%',
  'while the access to the invoices is given as to any customer');

-- ── made a customer long after the leaving ──
update public.member_term_changes set applied_on = applied_on - 60 where member_id = pg_temp.u(212) and to_status = 'exited';
update public.profiles set street = '9 new street', phone = '0600000000' where id = pg_temp.u(6);
select is(pg_temp.keep(1, 212, 0, 950)::jsonb ->> 'waits', 'false', 'somebody is made a customer long after the leaving');
select is((select first_name || ' ' || last_name || '|' || street || '|' || phone from public.billing_parties where member_id = pg_temp.u(212)), 'Bo Stays||',
  'with the name, and without what the account says since');

select * from finish();
rollback;
