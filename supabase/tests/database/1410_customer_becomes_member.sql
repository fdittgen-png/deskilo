-- SPDX-License-Identifier: AGPL-3.0-or-later
-- A billing customer becomes a member with the one record they have (1410): the invoices, the open rentals, the order, the
-- addresses, the group and the sales policy of before stay on it, and the plan of after joins them. What was rented is on one
-- invoice each. Somebody without both rights, an archived customer, one met once and a member are refused, each beside a
-- customer who is taken. An access to the invoices given before gives each invoice once, also with the login of a member.
begin;
select plan(57);

create function pg_temp.u(n int) returns uuid language sql as $$
  select ('00000000-0000-4000-8000-00001410' || lpad(n::text, 4, '0'))::uuid;
$$;
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'becomes-' || n || '@example.test', '', now(), now(), now() from generate_series(1, 6) n;
-- 1 the owner, 2 who manages the customers only, 3 who manages the members only, 4 the owner of the other business, 5 the
-- person who has access to the invoices of 211 and signs in as the member later, 6 a member without a right
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, role_permissions, feature_flags,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address)
select pg_temp.u(w.id), w.name, 'FR', 'EUR', 'Europe/Paris', pg_temp.u(w.owner), '{"member": ["makeReservations"]}',
       '{"invoicing": true, "standaloneInvoicing": true, "placeBooking": true, "billingCustomers": true, "spaceRental": true, "managedProfiles": true, "salesOrders": true, "stockManagement": true, "customerItemCodes": true, "customRoles": true}',
       'vat_registered', 'FR40303265045', '30326504500014', '4 avenue de Castelnau', 'Pézenas', '34120',
       '4 avenue de Castelnau, 34120 Pézenas'
  from (values (101, 'Becomes a member', 1), (102, 'Other', 4)) w(id, name, owner);
update public.workspaces set vat_regime_confirmed_at = now(),
       booking_rules = coalesce(booking_rules, '{}') || '{"advance_horizon_days": 3650, "open_weekdays": [1, 2, 3, 4, 5, 6, 7], "work_start_minutes": 0, "work_end_minutes": 1440}'
 where id in (pg_temp.u(101), pg_temp.u(102));
delete from public.validation_policies where workspace_id in (pg_temp.u(101), pg_temp.u(102));
insert into public.vat_rates (workspace_id, label, percent, category, is_default, active, valid_from)
select pg_temp.u(w), 'Normal 20 %', 20, 'S', true, true, '2000-01-01' from unnest(array[101, 102]) w
on conflict do nothing;
delete from public.fee_bands where workspace_id = pg_temp.u(101);
insert into public.fee_bands (workspace_id, from_pct, to_pct, fee_cents, overage_fee_cents) values (pg_temp.u(101), 0, 100, 30000, 1000);
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active', '2026-01-01'),
  (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, false, 'active', '2026-01-01'),
  (pg_temp.u(206), pg_temp.u(101), pg_temp.u(6), false, false, 'active', '2026-01-01'),
  (pg_temp.u(214), pg_temp.u(102), pg_temp.u(4), true, true, 'active', '2026-01-01');
do $$ declare r uuid; begin
  insert into public.workspace_roles (workspace_id, key, permissions)
  values (pg_temp.u(101), 'customers', array['manageBillingCustomers']) returning id into r;
  insert into public.workspace_role_members (workspace_id, role_id, member_id) values (pg_temp.u(101), r, pg_temp.u(202));
  insert into public.workspace_roles (workspace_id, key, permissions)
  values (pg_temp.u(101), 'people', array['manageMembers']) returning id into r;
  insert into public.workspace_role_members (workspace_id, role_id, member_id) values (pg_temp.u(101), r, pg_temp.u(203));
end $$;
-- 211 the customer who becomes a member; 212 an archived one; 213 one met once; 215 a company without a person; 216 a person
-- whose record somebody else changed; 217 a customer of the other business; 218 one whose access to the invoices ends
insert into public.members (id, workspace_id, user_id, status, origin, subscription_pct, overage_policy, customer_capacity, member_number, one_time, joined_at)
select pg_temp.u(c.id), pg_temp.u(c.ws), null, 'customer', 'delegated', 0, 'blocked', case when c.id = 215 then 'business' else 'consumer' end, 'C-' || c.id, c.once, now() - interval '3 months'
  from (values (211, 101, false), (212, 101, false), (213, 101, true), (215, 101, false), (216, 101, false), (217, 102, false), (218, 101, false)) c(id, ws, once);
insert into public.billing_parties (member_id, workspace_id, company, first_name, last_name, street, city, postal_code, country_code, email, archived_at)
select pg_temp.u(c.id), pg_temp.u(c.ws), c.company, c.first, c.last, '2 rue Y', 'Pézenas', '34120', 'FR', c.id || '@example.test', c.gone
  from (values (211, 101, '', 'Nadia', 'Rocher', null::timestamptz), (212, 101, '', 'Paul', 'Parti', now()), (213, 101, '', 'Eva', 'Once', null),
               (215, 101, 'Atelier Plume', '', '', null), (216, 101, '', 'Omar', 'Moved', null), (217, 102, '', 'Lin', 'Other', null), (218, 101, '', 'Ida', 'Ends', null)) c(id, ws, company, first, last, gone);
insert into public.sites (workspace_id, name, is_default) values (pg_temp.u(101), 'Main', true);
insert into public.levels (id, workspace_id, name, bookable_as_whole) values (pg_temp.u(301), pg_temp.u(101), 'Rez', true);
insert into public.offices (id, workspace_id, level_id, name, x, y, w, h) values
  (pg_temp.u(311), pg_temp.u(101), pg_temp.u(301), 'Hall', 0, 0, 10, 10);
insert into public.services (id, workspace_id, name, price_cents) values (pg_temp.u(601), pg_temp.u(101), 'Panel', 1000);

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
-- the customer n made a member by person [p_by], with the revision the person read
-- and with [p_keep] as the answer about the access to the invoices given before, or without one
create function pg_temp.become(p_by int, n int, p_revision int, p_req int, p_keep boolean default null) returns text language sql as $$
  select pg_temp.q(p_by, format('select public.billing_customer_becomes_member_v1(%L, %L, %L, %L%s)::text',
    pg_temp.u(101), pg_temp.u(n), p_revision, pg_temp.u(p_req), ', p_keep_access => ' || p_keep));
$$;
-- the hall for two hours from [p_from] rented to a record, as it was booked at the time
create function pg_temp.hall(n int, p_from timestamptz) returns uuid language sql as $$
  select (public.space_rental_put(pg_temp.u(101), pg_temp.u(n), 'office', pg_temp.u(311), p_from, p_from + interval '2 hours', 'hour')).id;
$$;
create function pg_temp.month(p_back int) returns text language sql as $$
  select to_char(public.workspace_today(pg_temp.u(101)) - make_interval(months => p_back), 'YYYY-MM');
$$;
-- one rental on an invoice of its own: its invoice, or the refusal
create function pg_temp.own_invoice(n int, p_charge uuid, p_req int) returns text language plpgsql as $f$
declare v text;
begin
  v := pg_temp.q(1, format('select public.save_standalone_invoice_draft_v1(%L, null, null, %L, %L, %L, %L, %L, %L::jsonb)::text',
    pg_temp.u(101), pg_temp.u(n), public.workspace_today(pg_temp.u(101)), public.workspace_today(pg_temp.u(101)) + 30, '', '',
    jsonb_build_array(jsonb_build_object('reservation_charge_id', p_charge))));
  if v like 'ERR%' then return v; end if;
  v := pg_temp.q(1, format('select public.issue_standalone_invoice_v1(%L, %L, 1, %L)::text', pg_temp.u(101), v::jsonb ->> 'draft_id', pg_temp.u(p_req)));
  return case when v like 'ERR%' then v else 'issued' end;
end $f$;
-- what waits for an invoice of its own
create function pg_temp.open(n int) returns text language sql as $$
  select count(*) || ' ' || coalesce(sum((c ->> 'amount_cents')::int), 0)
    from jsonb_array_elements(pg_temp.q(1, format('select public.rental_charges_open_v1(%L, %L)::text', pg_temp.u(101), pg_temp.u(n)))::jsonb -> 'charges') c;
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;
select pg_temp.q(1, format('select public.set_price_rule_lines_v1(%L, %L, %L, %L::jsonb)::text', pg_temp.u(101), 'office', pg_temp.u(311), '[{"unit":"hour","price_minor":2400}]'));


-- ── before: what the customer 211 has ───────────────────────────────────────────────────────────────────────────────
-- a and b were in the month before, c and d are in this one, whatever the day and the hour: d is going on now and begins no
-- earlier than the month does, and c is on a day that is not today
create temp table rent (k text, id uuid);
insert into rent values
  ('a', pg_temp.hall(211, (pg_temp.month(1) || '-15 10:00+00')::timestamptz)),
  ('b', pg_temp.hall(211, (pg_temp.month(1) || '-16 10:00+00')::timestamptz)),
  ('c', pg_temp.hall(211, (pg_temp.month(0) || case extract(day from public.workspace_today(pg_temp.u(101))) when 15 then '-20' else '-15' end || ' 03:00+00')::timestamptz)),
  ('d', pg_temp.hall(211, greatest(date_trunc('minute', now()) - interval '10 minutes',
    (pg_temp.month(0) || '-01')::timestamp at time zone (select w.timezone from public.workspaces w where w.id = pg_temp.u(101)))));
create function pg_temp.rent(p text) returns uuid language sql security definer as $$ select id from rent where k = p $$;
create temp table before as
select pg_temp.own_invoice(211, pg_temp.rent('a'), 901) as invoice,
       pg_temp.q(1, format('select public.save_customer_group_v1(%L, %L, %L::jsonb)::text', pg_temp.u(101), pg_temp.u(902), '{"name": "Regulars", "code": "REG"}')) as grp,
       pg_temp.q(1, format('select public.save_customer_address_v1(%L, %L, %L, %L::jsonb)::text', pg_temp.u(101), pg_temp.u(903), pg_temp.u(211),
         '{"label": "Depot", "street": "1 rue Neuve", "city": "Paris", "country_code": "FR"}')) as address,
       pg_temp.q(1, format('select public.save_customer_order_draft_v1(%L, null, null, %L, null, null, %L, %L, %L::jsonb)::text', pg_temp.u(101), pg_temp.u(211), '', '',
         '[{"description": "Shelf", "quantity": "1", "unit_price": "100", "basis": "net", "supply": "general"}]')) as ord;
select is(pg_temp.q(1, format('select public.set_customer_group_v1(%L, %L, %L)::text', pg_temp.u(101), pg_temp.u(211), grp::jsonb ->> 'id'))::jsonb #>> '{group,code}',
  'REG', 'the customer is in a group') from before;
insert into public.billing_access_grants (workspace_id, financial_subject_id, request_id, inviter_user_id, principal_user_id, accepted_at)
values (pg_temp.u(101), pg_temp.u(211), gen_random_uuid(), pg_temp.u(1), pg_temp.u(5), now()),
       (pg_temp.u(101), pg_temp.u(218), gen_random_uuid(), pg_temp.u(1), pg_temp.u(6), now()),
       (pg_temp.u(101), pg_temp.u(218), pg_temp.u(970), pg_temp.u(1), null, null);
-- an access that ended earlier, and an invitation nobody answered in time, are no access
insert into public.billing_access_grants (workspace_id, financial_subject_id, request_id, inviter_user_id, principal_user_id, accepted_at, revoked_at, revoked_by_user_id, invited_at, expires_at)
values (pg_temp.u(101), pg_temp.u(215), gen_random_uuid(), pg_temp.u(1), pg_temp.u(6), now(), now(), pg_temp.u(1), now() - interval '9 days', now() + interval '1 day'),
       (pg_temp.u(101), pg_temp.u(215), gen_random_uuid(), pg_temp.u(1), null, null, null, null, now() - interval '9 days', now() - interval '1 day');
select is((select invoice from before) || ' ' || pg_temp.open(211), 'issued 3 14400', 'one rental is on an invoice, three wait for one');

-- ── who may, and which record ───────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.become(2, 211, 1, 911), 'ERR DKN01 a customer becomes a member by whoever manages the members too', 'the right to manage customers alone is not enough');
select is(pg_temp.become(3, 211, 1, 912), 'ERR DKN01 managing billing customers needs its own right', 'nor is the right to manage members');
select is(pg_temp.become(4, 211, 1, 913), 'ERR DKN01 managing billing customers needs its own right', 'nor being the owner of another business');
select is(left(pg_temp.become(1, 212, 1, 914), 9), 'ERR DKU17', 'an archived customer is brought back first');
select is(left(pg_temp.become(1, 213, 1, 915), 9), 'ERR DKU18', 'a customer met once is kept first');
select is(pg_temp.become(1, 206, 1, 916), 'ERR DKU04 unknown billing subject', 'a member is no customer to make a member of');
select is(pg_temp.become(1, 217, 1, 917), pg_temp.become(1, 206, 1, 918), 'a customer of another business gets the same answer');
select is(pg_temp.become(1, 216, 7, 919), 'ERR DKU05 1', 'a record somebody else changed is read again first');
update public.workspaces set feature_flags = feature_flags || '{"managedProfiles": false}' where id = pg_temp.u(101);
select is(left(pg_temp.become(1, 211, 1, 920), 6), 'ERR DK', 'without the members the business manages itself there is no such member');
update public.workspaces set feature_flags = feature_flags || '{"managedProfiles": true}' where id = pg_temp.u(101);
select is((select string_agg(distinct status, ' ') from public.members where id in (pg_temp.u(211), pg_temp.u(212), pg_temp.u(213), pg_temp.u(216))),
  'customer', 'a refusal changes nobody');

-- ── the access to the invoices given before is answered ─────────────────────────────────────────────────────────────
select is(pg_temp.become(1, 211, 1, 930), 'ERR DKU19 1', 'with an access to the invoices the command asks whether it stays');
select is(pg_temp.become(1, 218, 1, 932), 'ERR DKU19 2', 'an invitation that can still be taken is one too');
select is((select string_agg(distinct m.status, ' ') || ' ' || count(mi.member_id) || ' ' || count(g.id) from public.members m
             left join public.managed_identities mi on mi.member_id = m.id
             left join public.billing_access_grants g on g.financial_subject_id = m.id and g.revoked_at is null
            where m.id in (pg_temp.u(211), pg_temp.u(218))), 'customer 0 3', 'and without an answer nothing is written');

-- ── the customer becomes a member ───────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.become(1, 211, 1, 930, true)::jsonb, jsonb_build_object('subject_id', pg_temp.u(211), 'revision', 1), 'the answer names the record and its revision');
select is(pg_temp.become(1, 211, 1, 930, true)::jsonb ->> 'replayed', 'true', 'the same request again is answered as it was');
select is((select concat_ws(' | ', m.status, m.managed_name, m.managed_by = pg_temp.u(1), m.managed_access, m.user_id is null, m.plan_id is null, m.subscription_pct,
                            m.overage_policy = public.new_member_overage(m.workspace_id, 0), m.member_number, m.customer_capacity)
             from public.members m where m.id = pg_temp.u(211)),
  'active | Nadia ROCHER | t | {} | t | t | 0 | t | C-211 | consumer', 'the row is a member''s without an account, with the number and the terms of before');
select is((select concat_ws(' | ', i.identity ->> 'street', i.identity ->> 'email') from public.managed_identities i where i.member_id = pg_temp.u(211)),
  '2 rue Y | 211@example.test', 'the business keeps the details of the billing record for them');
select is((select count(*)::int from public.data_access_log l where l.subject_member_id = pg_temp.u(211) and l.actor_member_id = pg_temp.u(201) and l.category = 'profile'), 1,
  'and the log says who wrote them');
select is(pg_temp.become(1, 215, 1, 931)::jsonb ->> 'subject_id', pg_temp.u(215)::text, 'a company without a person is taken too');
select is((select managed_name from public.members where id = pg_temp.u(215)), 'Atelier Plume', 'a company without a person becomes a member under its name');

-- ── what hangs on the billing record is still read and saved ────────────────────────────────────────────────────────
select is(pg_temp.q(1, format('select public.customer_addresses_v1(%L, %L)::text', pg_temp.u(101), pg_temp.u(211)))::jsonb -> 0 ->> 'label', 'Depot', 'the addresses are read');
select is(pg_temp.q(1, format('select public.save_customer_address_v1(%L, %L, %L, %L::jsonb)::text', pg_temp.u(101), pg_temp.u(940), pg_temp.u(211),
  '{"label": "Shop", "street": "9 rue Neuve", "city": "Paris", "country_code": "FR"}'))::jsonb ->> 'label', 'Shop', 'a new one is saved');
select is(pg_temp.q(1, format('select public.archive_customer_address_v1(%L, %L, %L, true, 1)::text', pg_temp.u(101), pg_temp.u(941), (select address::jsonb ->> 'id' from before)))::jsonb ->> 'archived',
  'true', 'and one is put away');
select is((select g.code from public.members m join public.customer_groups g on g.id = m.customer_group_id where m.id = pg_temp.u(211)), 'REG', 'the group stays');
select is(pg_temp.q(1, format('select public.set_customer_group_v1(%L, %L, null)::text', pg_temp.u(101), pg_temp.u(211)))::jsonb -> 'group', 'null'::jsonb, 'it can be taken away');
select is(pg_temp.q(1, format('select public.set_customer_group_v1(%L, %L, %L)::text', pg_temp.u(101), pg_temp.u(211), (select grp::jsonb ->> 'id' from before)))::jsonb #>> '{group,code}',
  'REG', 'and given again');
select is(left(pg_temp.q(1, format('select public.set_customer_group_v1(%L, %L, %L)::text', pg_temp.u(101), pg_temp.u(206), (select grp::jsonb ->> 'id' from before))), 9),
  'ERR DKU04', 'a member who never was a customer has no group');
select is(pg_temp.q(1, format('select public.set_sales_policy_v1(%L, %L, %L, %L, false)::text', pg_temp.u(101), 'customer', pg_temp.u(211), 'partial_delivery'))::jsonb #>> '{partial_delivery,own}',
  'false', 'a sales policy of their own is saved');
select is((select concat_ws(' ', e.allowed, e.source) from public.sales_policy_effective(pg_temp.u(101), 'partial_delivery', pg_temp.u(211), null, null) e), 'f customer', 'and it holds');
select is(pg_temp.q(1, format('select public.save_customer_item_code_v1(%L, null, null, %L, %L::jsonb)::text', pg_temp.u(101), pg_temp.u(942),
  jsonb_build_object('customer_id', pg_temp.u(211), 'item_id', pg_temp.u(601), 'code', 'N-1'))) like 'ERR%', false, 'their own code of an item is saved');
select is(pg_temp.q(1, format('select public.billing_party_save_v1(%L, %L, %L::jsonb, 1)::text', pg_temp.u(101), pg_temp.u(211),
  '{"first_name": "Nadia", "last_name": "Rocher", "street": "5 rue Z", "city": "Lyon", "postal_code": "69001", "country_code": "FR"}'))::jsonb ->> 'revision', '2', 'the billing record itself is corrected');
select is(left(pg_temp.q(1, format('select public.billing_party_save_v1(%L, %L, %L::jsonb, 0)::text', pg_temp.u(101), pg_temp.u(206), '{"last_name": "X"}')), 9), 'ERR DKU04',
  'a member who never was a customer has none');
select is(left(pg_temp.q(1, format('select public.billing_customer_archive_v1(%L, %L, true, 2)::text', pg_temp.u(101), pg_temp.u(211))), 9), 'ERR DKU04', 'archiving stays for customers');
select is(pg_temp.q(1, format('select public.save_customer_order_draft_v1(%L, %L, 1, %L, null, null, %L, %L, %L::jsonb)::text', pg_temp.u(101), ord::jsonb ->> 'order_id', pg_temp.u(211), '', '',
  '[{"description": "Shelf", "quantity": "2", "unit_price": "100", "basis": "net", "supply": "general"}]'))::jsonb ->> 'version', '2', 'the open order is saved again') from before;

-- ── each cent once ──────────────────────────────────────────────────────────────────────────────────────────────────
-- the hall is one the business itself rents, open to none of its members and closed to customers since
insert into public.suppliers (id, workspace_id, supplier_number, name) values (pg_temp.u(313), pg_temp.u(101), '1', 'Landlord');
insert into public.room_rentals (id, workspace_id, office_id, supplier_id, available_from, currency, status)
values (pg_temp.u(314), pg_temp.u(101), pg_temp.u(311), pg_temp.u(313), '2020-01-01', 'EUR', 'active');
select throws_ok($$select pg_temp.hall(211, now() + interval '20 days')$$, 'DKK48', null, 'a new rental is judged as every member''s is');
select is(pg_temp.q(1, format('select public.check_in_reservation(%L)::text', (select c.reservation_id from public.reservation_charges c where c.id = pg_temp.rent('d')))), '', 'a rental of before is checked in');
select is((select r.status from public.reservations r join public.reservation_charges c on c.reservation_id = r.id where c.id = pg_temp.rent('d')), 'checked_in', 'and it is');
select is(pg_temp.q(1, format('select public.request_subscription_change(%L, 100)::text', pg_temp.u(211)))::jsonb ->> 'state', 'applied', 'the new member gets a plan');
select is(pg_temp.own_invoice(211, pg_temp.rent('b'), 950) || ' ' || pg_temp.open(211), 'issued 2 9600', 'the rental of the month that is over goes on an invoice of its own');
select ok(pg_temp.q(1, format('select public.create_invoice(%L, %L, %L)::text', pg_temp.u(101), pg_temp.u(211), pg_temp.month(0))) not like 'ERR%', 'the running month is invoiced');
select is(pg_temp.open(211), '0 0', 'nothing waits any more');
select is(left(pg_temp.own_invoice(211, pg_temp.rent('c'), 951), 9), 'ERR DKI04', 'what is on the month is not invoiced a second time');
select is((select sum((l ->> 'amount_cents')::int)::int from public.invoices i cross join jsonb_array_elements(i.lines) l
            where i.member_id = pg_temp.u(211) and l ->> 'kind' is distinct from 'subscription'), 4 * 4800, 'the invoices hold the four rentals once each');
select is((select string_agg(distinct i.member_id::text, ' ') || ' ' || count(*) || ' ' || count(*) filter (where i.lines @> '[{"kind": "subscription"}]') from public.invoices i where i.member_id = pg_temp.u(211)),
  pg_temp.u(211) || ' 3 1', 'the invoice of before and the plan of after stand on one record');
select is((select string_agg(distinct split_part(i.member_address, E'\n', 1), ' / ') from public.invoices i where i.member_id = pg_temp.u(211) and i.lines @> '[{"kind": "subscription"}]'),
  '5 rue Z', 'the month''s invoice prints the address of the billing record');
-- the month before is no month of a member: no plan is charged for it
select is((select s ->> 'fee_cents' from (select pg_temp.q(1, format('select public.member_statement(%L, %L)::text', pg_temp.u(211), pg_temp.month(1)))::jsonb as s) x), '0', 'no plan is owed for the month before');

-- ── the access to the invoices given before ─────────────────────────────────────────────────────────────────────────
create function pg_temp.mine() returns text language sql as $$
  select count(*) || ' ' || count(distinct i ->> 'id') || ' ' || string_agg(distinct i ->> 'access', ',')
    from jsonb_array_elements(pg_temp.q(5, 'select public.my_finance_overview_v2()::text')::jsonb -> 'invoices') i;
$$;
-- what a person used, as account [n] reads it in their own activity
create function pg_temp.usage(n int) returns text language sql as $$
  select jsonb_array_length(pg_temp.q(n, $q$select public.my_financial_activity_v2('usage')::text$q$)::jsonb)::text;
$$;
insert into public.usage_records (workspace_id, member_id, period, reserved_from, reserved_to, counted_minutes, reserved_minutes, space_label)
values (pg_temp.u(101), pg_temp.u(211), pg_temp.month(0), now() - interval '3 hours', now() - interval '1 hour', 120, 120, 'A1');
select is(pg_temp.mine(), '3 3 billing_grant', 'whoever kept the access reads the invoices, those of the member among them');
select is(jsonb_array_length(pg_temp.q(5, $q$select public.my_financial_activity_v2('invoices')::text$q$)::jsonb), 3, 'their activity lists the three invoices');
select is(pg_temp.usage(5), '0', 'and nothing of what the member used');
update public.members set user_id = pg_temp.u(5), claimed_at = now() where id = pg_temp.u(211);
select is(pg_temp.mine(), '3 3 member', 'signed in as the member, they read each invoice once');
select is(pg_temp.usage(5), '1', 'and what they used themselves');
-- ── the access ends with the change ─────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.become(1, 218, 1, 932, false)::jsonb ->> 'subject_id', pg_temp.u(218)::text, 'a customer becomes a member and the access given before ends');
select is((select count(*) || ' ' || count(*) filter (where g.revoked_at is not null and g.revoked_by_user_id = pg_temp.u(1))
             from public.billing_access_grants g where g.financial_subject_id = pg_temp.u(218)), '2 2', 'the access and the open invitation are ended by whoever did it');
-- ── who left keeps the record of the customer they were ───────────────────────────────────────────────────────────────────────────
update public.members set status = 'exited' where id = pg_temp.u(215);
select is(pg_temp.q(1, format('select public.billing_party_save_v1(%L, %L, %L::jsonb, 1)::text', pg_temp.u(101), pg_temp.u(215), '{"company": "X"}'))::jsonb ->> 'company', 'X', 'who left stays the customer they were');
select ok(not has_function_privilege('authenticated', 'public.customer_record_kept(public.members)', 'execute')
      and not has_function_privilege('anon', 'public.billing_customer_becomes_member_v1(uuid, uuid, integer, uuid, boolean)', 'execute'), 'nobody asks the inner question, and nobody signed out the command');
select * from finish();
rollback;
