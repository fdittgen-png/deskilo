-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #3855 / #4690 step 2 (1107): a supplier and a member of the same business are linked as one person by a command that
-- needs purchases and billing customers both; the same link again changes nothing, a link changed meanwhile is refused,
-- a merged person is followed, the column is never written by hand. A member who leaves keeps their roles' records:
-- the teacher's member link is cleared and those who manage members are told; the supplier link goes on erasure only.
-- Rolled back.
begin;
select plan(23);

create function pg_temp.u(n int) returns uuid language sql as $$
  select ('00000000-0000-4000-8000-00003855' || lpad(n::text, 4, '0'))::uuid;
$$;
create function pg_temp.act_as(p_user uuid) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', p_user, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
end;
$$;
create function pg_temp.back() returns void language plpgsql as $$
begin
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
end;
$$;
grant execute on all functions in schema pg_temp to authenticated;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'party3855-' || n || '@example.test', '', now(), now(), now()
  from generate_series(1, 5) n;
-- 1 the owner, 2 an admin who manages purchases only, 3 and 5 members who also supply, 4 a member of another business
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, role_permissions) values
  (pg_temp.u(101), 'Party 3855', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"admin": ["managePurchases"], "member": []}'),
  (pg_temp.u(102), 'Other 3855', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(4), '{}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, true, 'active', '2026-01-01'),
  (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, false, 'active', '2026-01-01'),
  (pg_temp.u(204), pg_temp.u(102), pg_temp.u(4), true, true, 'active', '2026-01-01'),
  (pg_temp.u(205), pg_temp.u(101), pg_temp.u(5), false, false, 'active', '2026-01-01');
insert into public.suppliers (id, workspace_id, supplier_number, name) values
  (pg_temp.u(301), pg_temp.u(101), '1', 'Mats by Tom'),
  (pg_temp.u(302), pg_temp.u(101), '2', 'Towels by Ana');
insert into public.session_practitioners (id, workspace_id, display_name, member_id) values
  (pg_temp.u(401), pg_temp.u(101), 'Tom', pg_temp.u(203));

select pg_temp.act_as(pg_temp.u(2));
select throws_ok(format($$select public.supplier_party_link_v1(%L, %L)$$, pg_temp.u(301), pg_temp.u(203)),
  'DKN01', null, 'purchases alone do not link a supplier to a member');
select pg_temp.back();

select pg_temp.act_as(pg_temp.u(1));
select is((public.supplier_party_link_v1(pg_temp.u(301), pg_temp.u(203)) ->> 'changed')::boolean, true,
  'the owner links the supplier to the member');
select pg_temp.back();
select is((select person_id from public.suppliers where id = pg_temp.u(301)),
  (select person_id from public.members where id = pg_temp.u(203)), 'the supplier is the member''s person');
select pg_temp.act_as(pg_temp.u(2));
select is(public.supplier_party_members_v1(pg_temp.u(101)) -> 0 ->> 'member', pg_temp.u(203)::text,
  'a purchases manager reads which member the supplier is');
select pg_temp.back();
select pg_temp.act_as(pg_temp.u(4));
select throws_ok(format($$select public.supplier_party_members_v1(%L)$$, pg_temp.u(101)), 'DKN01', null,
  'another business does not read them');
select pg_temp.back();
select is((select count(*)::int from public.events where workspace_id = pg_temp.u(101) and type = 'supplier_party_link'),
  1, 'the link leaves one event');

select pg_temp.act_as(pg_temp.u(1));
select is((public.supplier_party_link_v1(pg_temp.u(301), pg_temp.u(203),
  (select person_id from public.suppliers where id = pg_temp.u(301))) ->> 'changed')::boolean, false,
  'the same link again changes nothing');
select throws_ok(format($$select public.supplier_party_unlink_v1(%L, %L)$$, pg_temp.u(301), pg_temp.u(999)),
  'DKU09', null, 'an unlink over a link that is not the one seen is refused');
select throws_ok(format($$select public.supplier_party_link_v1(%L, %L)$$, pg_temp.u(301), pg_temp.u(204)),
  'DKU08', null, 'a member of another business is not a subject here');
select pg_temp.back();
select throws_ok(format($$update public.suppliers set person_id = null where id = %L$$, pg_temp.u(301)),
  'DKU09', null, 'the link is never written by hand, whoever writes');

-- a merge: the member's person is merged into another; the link follows it
insert into public.directory_people (id) values (pg_temp.u(501));
update public.directory_people set merged_into = pg_temp.u(501)
 where id = (select person_id from public.members where id = pg_temp.u(203));
select is(public.directory_person_canonical((select person_id from public.suppliers where id = pg_temp.u(301))),
  pg_temp.u(501), 'the link resolves through the merge');

select pg_temp.act_as(pg_temp.u(1));
select is((public.supplier_party_unlink_v1(pg_temp.u(301),
  (select person_id from public.suppliers where id = pg_temp.u(301))) ->> 'changed')::boolean, true,
  'the owner unlinks over the link seen');
select is((public.supplier_party_link_v1(pg_temp.u(301), pg_temp.u(203)) ->> 'person_id')::uuid, pg_temp.u(501),
  'a new link names the merged person');
select pg_temp.back();

-- leaving: the teacher and the supplier stay, the teacher's member link goes, the supplier link stays
update public.members set status = 'exited' where id = pg_temp.u(203);
select is((select member_id from public.session_practitioners where id = pg_temp.u(401)), null,
  'the teacher stays without the member who left');
select ok((select person_id from public.suppliers where id = pg_temp.u(301)) is not null,
  'leaving does not unlink the supplier');
select is((select jsonb_array_length(payload -> 'teachers') from public.events
            where workspace_id = pg_temp.u(101) and type = 'member_roles_left'), 1,
  'those who manage members are told which roles are left without their person');
select ok(not public.event_type_waits_for_decision('member_roles_left'), 'the notice waits for no decision');
select is((select (payload ->> 'suppliers')::int from public.events
            where workspace_id = pg_temp.u(101) and type = 'member_roles_left'), 1,
  'the notice counts the supplier records, it does not name them');
select ok(not (select public_consent from public.session_practitioners where id = pg_temp.u(401)),
  'the member''s consent to the public page goes with them');

-- erasure: the supplier link goes when no other subject of the business is that person
select pg_temp.act_as(pg_temp.u(1));
select public.supplier_party_link_v1(pg_temp.u(302), pg_temp.u(205));
select pg_temp.back();
select set_config('deskilo.member_erasure', 'on', true);
update public.members set status = 'exited' where id = pg_temp.u(205);
select set_config('deskilo.member_erasure', '', true);
select is((select person_id from public.suppliers where id = pg_temp.u(302)), null,
  'erasure unlinks the supplier, which stays');
select is((select count(*)::int from public.suppliers where id = pg_temp.u(302)), 1, 'the supplier record stays');

-- a supplier is linked only to a present member: who left, or was erased, is no subject any more
select pg_temp.act_as(pg_temp.u(1));
select throws_ok(format($$select public.supplier_party_link_v1(%L, %L)$$, pg_temp.u(302), pg_temp.u(205)),
  'DKU08', null, 'an erased member is not linked again');
select throws_ok(format($$select public.supplier_party_link_v1(%L, %L)$$, pg_temp.u(302), pg_temp.u(203)),
  'DKU08', null, 'nor is a member who left');
select pg_temp.back();

select * from finish();
rollback;
