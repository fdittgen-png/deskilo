-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The comparison before a joining reads the profile a business keeps for somebody: a number that differs is shown on both sides,
-- one that is not entered says so, and one the reader may not see stops the joining whatever it is. The record that stays takes
-- the numbers it has none of, a separation gives them back, and an erasure takes the kept profile of a joined record with it.
begin;
select plan(51);

create function pg_temp.u(n int) returns uuid language sql as $$
  select ('00000000-0000-4000-8000-00001459' || lpad(n::text, 4, '0'))::uuid;
$$;
-- 1 the owner; 2 manages members and customers, and no kept profile; 3 a member with a login; 4 another one with billing details
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'kept-' || n || '@example.test', '', now(), now(), now()
  from generate_series(1, 4) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, role_permissions, feature_flags)
values (pg_temp.u(101), 'Kept', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"member": ["makeReservations"]}',
        '{"billingCustomers": true, "managedProfiles": true, "customRoles": true, "invoicing": true, "standaloneInvoicing": true}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active'), (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active'),
  (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, false, 'active'), (pg_temp.u(204), pg_temp.u(101), pg_temp.u(4), false, false, 'active');
do $$ declare r uuid; begin
  insert into public.workspace_roles (workspace_id, key, permissions)
  values (pg_temp.u(101), 'desk', array['manageBillingCustomers', 'manageMembers', 'viewPersonalData']) returning id into r;
  insert into public.workspace_role_members (workspace_id, role_id, member_id) values (pg_temp.u(101), r, pg_temp.u(202));
end $$;
-- 301 to 309 have left and have a kept profile; 311 to 314 are customers
create temp table kept (n int, identity jsonb);
insert into kept values
  (301, '{"first_name": "Sophie", "last_name": "Martin", "country_code": "FR", "street": "1 rue Haute", "city": "Lille", "vat_id": "FR11111111111", "legal_id": "111111111"}'),
  (302, '{"first_name": "Sophie", "last_name": "Martin", "country_code": "FR"}'),
  (303, '{"first_name": "Sophie", "last_name": "Martin", "country_code": "FR", "vat_id": "FR33333333333"}'),
  (304, '{"first_name": "Sophie", "last_name": "Martin", "country_code": "FR", "vat_id": "FR44444444444"}'),
  (305, '{"first_name": "Sophie", "last_name": "Martin", "country_code": "FR", "phone": "+33600000000", "vat_id": "FR55555555555"}'),
  (306, '{"first_name": "Sophie", "last_name": "Martin", "country_code": "FR"}'),
  (308, '{"first_name": "Sophie", "last_name": "Martin", "country_code": "FR", "vat_id": "FR80808080808"}'),
  (309, '{"first_name": "Sophie", "last_name": "Martin", "country_code": "FR", "vat_id": "FR90909090909"}'),
  (307, '{"first_name": "Sophie", "last_name": "Martin", "country_code": "FR", "vat_id": "FR77777777777"}');
insert into public.members (id, workspace_id, status, managed_name, managed_identity)
select pg_temp.u(n), pg_temp.u(101), 'exited', 'Sophie Martin', public.managed_identity_public(identity) from kept;
insert into public.managed_identities (member_id, workspace_id, identity) select pg_temp.u(n), pg_temp.u(101), identity from kept;
insert into public.members (id, workspace_id, status) select pg_temp.u(n), pg_temp.u(101), 'customer' from generate_series(311, 314) n;
insert into public.billing_parties (member_id, workspace_id, first_name, last_name, vat_id, legal_id, country_code)
select pg_temp.u(n), pg_temp.u(101), 'Sophie', 'Martin', v, l, 'FR'
  from (values (204, '', ''), (311, 'FR22222222222', ''), (312, '', ''), (313, 'FR99999999999', '999999999'), (314, '', ''), (304, '', '')) x(n, v, l);

-- One call as somebody: the answer, or the code with its detail.
create function pg_temp.q(n int, p_sql text) returns jsonb language plpgsql as $$
declare v jsonb; v_detail text; begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(n), 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', pg_temp.u(n)::text, true);
  execute p_sql into v; return v;
exception when others then get stacked diagnostics v_detail = pg_exception_detail;
  return jsonb_build_object('code', sqlstate, 'detail', case when v_detail like '{%' then v_detail::jsonb else to_jsonb(v_detail) end, 'said', sqlerrm);
end $$;
create function pg_temp.preview(p_stays int, p_goes int, p_as int default 1) returns jsonb language sql as $$
  select pg_temp.q(p_as, format('select public.records_join_preview_v1(%L, %L, %L)', pg_temp.u(101), pg_temp.u(p_stays), pg_temp.u(p_goes)));
$$;
create function pg_temp.joins(p_stays int, p_goes int, p_req int, p_as int default 1) returns jsonb language sql as $$
  select pg_temp.q(p_as, format('select public.records_join_v1(%L, %L, %L, %L, %L)', pg_temp.u(101), pg_temp.u(p_stays), pg_temp.u(p_goes),
    pg_temp.preview(p_stays, p_goes) -> 'one_stays' ->> 'revision', pg_temp.u(p_req)));
$$;
create function pg_temp.separates(p_goes int, p_req int) returns jsonb language sql as $$
  select pg_temp.q(1, format('select public.records_separate_v1(%L, %L, %L)', pg_temp.u(101),
    (select id from public.record_joinings where goes_id = pg_temp.u(p_goes) and separated_at is null), pg_temp.u(p_req)));
$$;
create function pg_temp.identity(n int) returns jsonb language sql as $$
  select identity from public.managed_identities where member_id = pg_temp.u(n);
$$;
create function pg_temp.party(n int) returns text language sql as $$
  select vat_id || '/' || legal_id from public.billing_parties where member_id = pg_temp.u(n);
$$;

-- a value on both sides
select is(pg_temp.preview(301, 311) -> 'differs' -> 'vat_id', '{"one": "FR11111111111", "other": "FR22222222222"}'::jsonb,
          'two different VAT numbers are shown as different, and neither is lost: both are read');
select is(pg_temp.preview(301, 311) -> 'one_stays' -> 'refused', '["vat_id"]'::jsonb, 'they stand against the joining');
select is(pg_temp.joins(301, 311, 601) -> 'detail', '{"reasons": ["vat_id"]}'::jsonb, 'the joining says the same');
select is(array[pg_temp.identity(301) ->> 'vat_id', pg_temp.party(311)], array['FR11111111111', 'FR22222222222/'], 'and each record has its number still');
select is(pg_temp.preview(301, 303) -> 'one_stays' -> 'refused', '["vat_id"]'::jsonb, 'two kept profiles are compared as well');
select is(pg_temp.preview(304, 311) -> 'differs' -> 'vat_id', '{"one": "FR44444444444", "other": "FR22222222222"}'::jsonb,
          'a kept number counts too where the billing details of the record have none');

-- none entered
select is(pg_temp.preview(301, 312) -> 'differs' -> 'vat_id', '{"one": "FR11111111111", "other": ""}'::jsonb, 'a number one side has none of is shown as not entered');
select is(pg_temp.preview(301, 312) -> 'differs' -> 'street', '{"one": "1 rue Haute", "other": ""}'::jsonb, 'the address of the kept profile is read');
select is(pg_temp.preview(301, 312) -> 'not_shown', '[]'::jsonb, 'nothing is hidden from who manages the kept profile');
select ok((select count(*) > 0 from public.data_access_log where subject_member_id = pg_temp.u(301) and actor_member_id = pg_temp.u(201) and category = 'profile'),
          'the reading of a kept profile is recorded, as where it is opened');
select is((select count(*) from public.data_access_log where subject_member_id = pg_temp.u(312)), 0::bigint, 'that of billing details alone is not');

-- not visible
create temp table less as select pg_temp.preview(301, 312, 2) as with_number, pg_temp.preview(302, 312, 2) as without;
select ok((select with_number -> 'not_shown' ?& array['vat_id', 'legal_id', 'street', 'last_name'] from less), 'who may not open the kept profile is told which fields are not shown');
select is((select with_number -> 'one_stays' -> 'refused' from less), '["details_not_seen"]'::jsonb, 'that stops the joining');
select unalike((select with_number::text from less), '%11111111%', 'the number stands nowhere in the answer');
select is((select with_number -> 'other_stays' -> 'takes' from less), '[]'::jsonb, 'also not that there is one to take');
select is((select array[with_number -> 'not_shown', with_number -> 'differs', with_number -> 'one_stays' -> 'refused', with_number -> 'other_stays' -> 'takes'] from less),
          (select array[without -> 'not_shown', without -> 'differs', without -> 'one_stays' -> 'refused', without -> 'other_stays' -> 'takes'] from less),
          'a profile without a number is answered in the same way');
select is(pg_temp.joins(312, 301, 602, 2) -> 'detail', '{"reasons": ["details_not_seen"]}'::jsonb, 'the joining is refused to that person');
select is((select count(*) from public.data_access_log where actor_member_id = pg_temp.u(202)), 0::bigint, 'nothing was read, and nothing is recorded as read');
select is(pg_temp.preview(304, 312, 2) -> 'one_stays' -> 'refused', '["details_not_seen"]'::jsonb, 'billing details without a number do not say that there is none');
select is(pg_temp.preview(301, 312, 3) ->> 'code', 'DKN01', 'a member without the right may not ask');

-- The answer for a record that is not shown, without what tells two records apart openly: their ids and numbers.
create function pg_temp.hidden(n int, p_as int) returns text language sql as $$
  select replace((pg_temp.preview(n, 312, p_as) - 'numbers')::text, pg_temp.u(n)::text, 'x');
$$;
select is(pg_temp.hidden(308, 2), pg_temp.hidden(309, 2), 'two hidden records that differ only in a hidden number give the same answer');
select isnt(pg_temp.hidden(308, 1), pg_temp.hidden(309, 1), 'to who reads them they do not');
select is((select with_number -> 'one_stays' -> 'revision' from less), 'null'::jsonb, 'what is not shown has no revision');
select is(pg_temp.q(2, format('select public.records_join_v1(%L, %L, %L, null, %L)', pg_temp.u(101), pg_temp.u(312), pg_temp.u(301), pg_temp.u(610))) -> 'detail',
          '{"reasons": ["details_not_seen"]}'::jsonb, 'without a revision the joining is refused by the reason');
select is(pg_temp.q(1, format('select public.records_join_v1(%L, %L, %L, null, %L)', pg_temp.u(101), pg_temp.u(312), pg_temp.u(301), pg_temp.u(611))) ->> 'code',
          'DKU23', 'also to who reads both, as long as the two were not read');

-- the record that stays takes what it has none of
select is(pg_temp.preview(312, 301) -> 'one_stays' -> 'takes', '["legal_id", "vat_id"]'::jsonb, 'the preview names the numbers that are taken over');
select is(pg_temp.joins(312, 301, 603) -> 'takes', '["legal_id", "vat_id"]'::jsonb, 'the joining takes them');
select is(pg_temp.party(312), 'FR11111111111/111111111', 'they stand in the billing details of the record that stays');
select is((select taken from public.record_joinings where goes_id = pg_temp.u(301)), '{"vat_id": "party", "legal_id": "party"}'::jsonb, 'the joining remembers where they were written, not what');
select is(pg_temp.identity(301) ->> 'vat_id', 'FR11111111111', 'the record that goes keeps its own');
select is(pg_temp.preview(301, 311) -> 'one_stays' -> 'refused' ? 'joined', true, 'a record joined before is not joined again');
select is(pg_temp.preview(312, 311) -> 'one_stays' -> 'refused', '["vat_id"]'::jsonb, 'the number that was taken counts in the next comparison');
select is(pg_temp.separates(301, 604) ->> 'code', null, 'the joining is taken back');
select is(pg_temp.party(312), '/', 'and the numbers with it');
select is(pg_temp.joins(302, 313, 605) ->> 'code', null, 'a kept profile that stays');
select is(pg_temp.identity(302), '{"first_name": "Sophie", "last_name": "Martin", "country_code": "FR", "vat_id": "FR99999999999", "legal_id": "999999999"}'::jsonb,
          'takes them into the kept profile, and keeps the rest');
update public.managed_identities set identity = identity || '{"vat_id": "FR88888888888"}' where member_id = pg_temp.u(302);
select is(pg_temp.separates(313, 606) ->> 'code', null, 'a number that was corrected since is no obstacle');
select is(pg_temp.identity(302) ->> 'vat_id', 'FR88888888888', 'and stays as it was corrected');
select is(pg_temp.identity(302) ? 'legal_id', false, 'the untouched one goes back');

-- a login that stays has its own profile, which nobody else fills
select is(pg_temp.preview(203, 305) -> 'one_stays' -> 'apart', '["vat_id"]'::jsonb, 'a number that a profile with a login lacks stays with the record that goes, and is named');
select is(pg_temp.joins(203, 305, 607) ->> 'code', null, 'the two are joined');
select is((select vat_id from public.profiles where id = pg_temp.u(3)), '', 'the profile of the account is not written');

-- erasing the person takes the kept profile of the joined record too
select is(pg_temp.q(3, format('select ''"done"''::jsonb from public.erase_my_membership(%L)', pg_temp.u(101))), '"done"'::jsonb, 'the member erases their data');
select is(pg_temp.identity(305), null, 'the kept profile of the joined record is gone');
select is(pg_temp.identity(307) ->> 'vat_id', 'FR77777777777', 'that of somebody else is not touched');
select is(pg_temp.joins(204, 301, 613) -> 'takes', '["legal_id", "vat_id"]'::jsonb, 'a login with billing details takes the numbers');
select is(pg_temp.party(204), 'FR11111111111/111111111', 'they stand in its billing details');
select is(pg_temp.q(4, format('select ''"done"''::jsonb from public.erase_my_membership(%L)', pg_temp.u(101))), '"done"'::jsonb, 'that person erases their data too');
select is((select count(*) from public.record_joinings r, unnest(array['FR11111111111', '111111111']) v
            where strpos(r::text, v) > 0 or strpos(r::text, md5(v)) > 0), 0::bigint,
          'after the erasure neither number is found in the joinings, nor a digest of one');
select is(pg_temp.separates(301, 614) ->> 'code', null, 'the two can still be separated');
select is(pg_temp.party(204), 'FR11111111111/111111111', 'nothing is taken out for a record that was emptied');
select * from finish();
rollback;
