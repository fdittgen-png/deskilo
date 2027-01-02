-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Who has left a business keeps a name there for those who manage its members, and nothing else of the profile; after an erasure
-- nobody reads it (1608). Leaving writes one entry for the same readers, with the bookings still ahead, which stay. The export
-- of one's own data holds the sign-in address, and never_seen stands only where it is known. Rolled back.
begin;
select plan(50);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00001604' || lpad(n::text, 4, '0'))::uuid;
$$;
-- From here on person [n] asks, as the app does.
create function pg_temp.who(n int) returns void language sql as $$
  select set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated')::text, true);
$$;
-- What person [n] is answered about person [p] in the business [p_space], as text.
create function pg_temp.reads(n int, p int, p_space int default 100) returns text language plpgsql as $f$
declare
  v jsonb;
  v_space uuid := pg_temp.u(p_space);
  v_person uuid := pg_temp.u(p);
begin
  perform pg_temp.who(n);
  set local role authenticated;
  v := public.member_profiles(v_space, array[v_person]);
  reset role;
  return v::text;
end $f$;
-- How many entries that somebody left person [n] reads.
create function pg_temp.entries(n int) returns int language plpgsql as $f$
declare
  v int;
  v_space uuid := pg_temp.u(100);
begin
  perform pg_temp.who(n);
  set local role authenticated;
  select count(*) into v from public.events where workspace_id = v_space and type = 'member_left';
  reset role;
  return v;
end $f$;
-- Person [n] leaves.
create function pg_temp.leaves(n int) returns void language plpgsql as $f$
declare v_space uuid := pg_temp.u(100);
begin
  perform pg_temp.who(n);
  set local role authenticated;
  perform public.leave_workspace(v_space);
  reset role;
end $f$;

-- Person [n] erases the membership in the business [p_space].
create function pg_temp.erases(n int, p_space int) returns void language plpgsql as $f$
declare v_space uuid := pg_temp.u(p_space);
begin
  perform pg_temp.who(n);
  set local role authenticated;
  perform public.erase_my_membership(v_space);
  reset role;
end $f$;

-- 1 owner · 2 administrator who manages members · 3 member · 4 leaves with bookings · 5 waits · 6 stranger · 7 erases · 8 is in three businesses
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at, last_sign_in_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'p' || n || '@left.test', '', now(), now(), now(),
       case when n <> 3 then now() end
  from generate_series(1, 8) n;
update public.profiles set display_name = 'Person ' || right(id::text, 1), phone = 'PHONE-CANARY', last_name = 'LAST-CANARY',
       status_text = 'STATUS-CANARY', avatar_path = id || '/avatar', whatsapp = '+33600001604'
 where id in (select pg_temp.u(n) from generate_series(1, 8) n);
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, environment, role_permissions, feature_flags)
values (pg_temp.u(100), 'Left shop', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), 'dev', '{"admin":["manageMembers"]}', '{}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status)
select pg_temp.u(200 + n), pg_temp.u(100), pg_temp.u(n), n = 1, n in (1, 2), case when n = 5 then 'pending' else 'active' end
  from unnest(array[1, 2, 3, 4, 5, 7]) n;
insert into public.levels (id, workspace_id, name) values (pg_temp.u(301), pg_temp.u(100), 'L');
insert into public.offices (id, workspace_id, level_id, name, x, y, w, h) values (pg_temp.u(302), pg_temp.u(100), pg_temp.u(301), 'O', 0, 0, 10, 10);
insert into public.desks (id, workspace_id, office_id, x, y, w, h) values (pg_temp.u(303), pg_temp.u(100), pg_temp.u(302), 1, 1, 4, 2);
insert into public.seats (id, workspace_id, desk_id, x, y) values (pg_temp.u(304), pg_temp.u(100), pg_temp.u(303), 1, 1);
insert into public.reservations (id, workspace_id, member_id, seat_id, starts_at, ends_at)
select pg_temp.u(400 + n), pg_temp.u(100), pg_temp.u(204), pg_temp.u(304),
       date_trunc('day', now()) + make_interval(days => n, hours => 9), date_trunc('day', now()) + make_interval(days => n, hours => 12)
  from generate_series(2, 4) n;
update public.reservations set status = 'cancelled' where id = pg_temp.u(404);

-- ── never seen only where it is known ───────────────────────────────────────────────────────────────────────────────
select is(pg_temp.reads(1, 3)::jsonb -> 0 -> 'community' ? 'never_seen', false, 'a hidden presence says nothing of a sign-in');
insert into public.account_field_audience (user_id, field, audience)
select pg_temp.u(n), 'presence', 'my_spaces' from unnest(array[3, 4]) n
on conflict do nothing;
select is(pg_temp.reads(1, 3)::jsonb -> 0 -> 'community' ->> 'never_seen', 'true', 'who shows it and never signed in is said so');
select is(pg_temp.reads(1, 4)::jsonb -> 0 -> 'community' ? 'never_seen', false, 'who signed in is not');

-- ── leaving ─────────────────────────────────────────────────────────────────────────────────────────────────────────
select lives_ok($$select pg_temp.leaves(4)$$, 'a member with bookings leaves');
select is((select status::text from public.members where id = pg_temp.u(204)), 'exited', 'and has left');
select is((select jsonb_agg(payload)::text from public.events where type = 'member_left'), '[{"bookings": 2}]', 'one entry, with the bookings ahead');
select is((select actor_member_id::text || status from public.events where type = 'member_left'), pg_temp.u(204) || 'applied', 'it names who left and waits for nobody');
select lives_ok($$select pg_temp.leaves(4)$$, 'leaving again is no fault');
select lives_ok($$select pg_temp.leaves(5)$$, 'who only waited takes the request back');
select lives_ok($$select pg_temp.leaves(6)$$, 'and a stranger changes nothing');
select is((select count(*)::int from public.events where type = 'member_left'), 1, 'there is still one entry');
select is((select count(*)::int from public.reservations where member_id = pg_temp.u(204) and status = 'reserved'), 2, 'the bookings stay');
select is(public.event_type_waits_for_decision('member_left'), false, 'the entry waits for no decision');

-- ── who reads the entry ─────────────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.entries(1), 1, 'the owner reads that somebody left');
select is(pg_temp.entries(2), 1, 'so does who manages the members');
select is(pg_temp.entries(3), 0, 'a member does not');
select is(pg_temp.entries(4), 0, 'who left does not');
select is(pg_temp.entries(6), 0, 'a stranger does not');

-- ── who reads the name ──────────────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.reads(1, 4), jsonb_build_array(jsonb_build_object('id', pg_temp.u(4), 'purposes', array['name'], 'name', jsonb_build_object('display_name', 'Person 4')))::text,
  'the owner reads the name and nothing else');
select is(pg_temp.reads(2, 4), pg_temp.reads(1, 4), 'so does who manages the members');
select is(pg_temp.reads(3, 4), '[]', 'a member reads nothing');
select is(pg_temp.reads(6, 4), '[]', 'a stranger reads nothing');
select is(pg_temp.reads(4, 1), '[]', 'who left reads nobody');

-- ── whoever frees the bookings ──────────────────────────────────────────────────────────────────────────────────────
select pg_temp.who(1);
select lives_ok($$select public.cancel_reservation(pg_temp.u(402))$$, 'who manages the bookings frees one of who left');
select is((select status::text from public.reservations where id = pg_temp.u(402)), 'cancelled', 'and the place is free');

-- ── an erasure takes the name ───────────────────────────────────────────────────────────────────────────────────────
select pg_temp.who(7);
select lives_ok($$select public.erase_my_membership(pg_temp.u(100))$$, 'a member erases the membership');
select is(pg_temp.reads(1, 7), '[]', 'the owner reads no name of them');
select is(pg_temp.reads(2, 7), '[]', 'nor does who manages the members');

-- who has left can still erase what is kept of them
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, environment, role_permissions, feature_flags)
select pg_temp.u(n), 'Left shop ' || n, 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), case when n = 101 then 'prod' else 'dev' end, '{}', '{}'
  from unnest(array[101, 102]) n;
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status)
select pg_temp.u(n * 10 + p), pg_temp.u(n), pg_temp.u(p), p = 1, p = 1, 'active'
  from (values (101, 1), (102, 1), (102, 4), (100, 8), (101, 8), (102, 8)) v(n, p);
select lives_ok($$select pg_temp.erases(4, 100)$$, 'who has left erases the membership');
select is(public.member_erased(pg_temp.u(204)), true, 'it is erased');
select is((select display_name from public.profiles where id = pg_temp.u(4)), 'Person 4', 'the profile stays, another business needs it');
select is(pg_temp.reads(1, 4), '[]', 'and the business left reads no name');
select is((select count(*)::int from public.events where type = 'member_left'), 1, 'the erasure writes no second entry');
select throws_ok($$select pg_temp.erases(4, 100)$$, 'DKK28', null, 'what is erased is not erased again');
reset role;

-- a business and its test side are one: an erasure in either takes the name in both
update public.workspaces set pair_id = pg_temp.u(900) where id in (pg_temp.u(100), pg_temp.u(101));
select is(public.workspace_twin_id(pg_temp.u(100)), pg_temp.u(101), 'the two businesses are a pair');
do $$ begin perform pg_temp.leaves(8); end $$;
update public.members set status = 'exited' where id = pg_temp.u(1018) and status <> 'exited';
select is(pg_temp.reads(1, 8) || pg_temp.reads(1, 8, 101), repeat(jsonb_build_array(jsonb_build_object('id', pg_temp.u(8), 'purposes', array['name'], 'name', jsonb_build_object('display_name', 'Person 8')))::text, 2),
  'who left both is named in both');
select lives_ok($$select pg_temp.erases(8, 101)$$, 'the membership of one side is erased');
select is((select display_name from public.profiles where id = pg_temp.u(8)), 'Person 8', 'the profile stays for the third business');
select is(pg_temp.reads(1, 8, 101), '[]', 'that side reads no name');
select is(pg_temp.reads(1, 8), '[]', 'nor does the other');
select is(pg_temp.reads(1, 8, 102)::jsonb -> 0 -> 'community' ->> 'display_name', 'Person 8', 'the third business reads it as before');

-- ── the export ──────────────────────────────────────────────────────────────────────────────────────────────────────
select pg_temp.who(3);
select is(public.export_my_personal_data_v1() -> 'profile' ->> 'sign_in_email', 'p3@left.test', 'the export holds the address one signs in with');
select is((select count(*)::int from generate_series(1, 7) n where n <> 3 and public.export_my_personal_data_v1()::text like '%p' || n || '@left.test%'), 0, 'and nobody else''s');
-- ── who was taken out by an administrator reads and is read the same ───────────────────────────────────────────────
reset role;
select pg_temp.who(2);
select lives_ok($$select public.request_member_status_change(pg_temp.u(203), 'exited')$$, 'who manages the members ends a membership');
reset role;
select is((select status::text from public.members where id = pg_temp.u(203)), 'exited', 'it is ended');
select is(pg_temp.reads(1, 3) || pg_temp.reads(2, 3), repeat(jsonb_build_array(jsonb_build_object('id', pg_temp.u(3), 'purposes', array['name'], 'name', jsonb_build_object('display_name', 'Person 3')))::text, 2),
  'who manages the members reads the name and nothing else');
select is(pg_temp.reads(7, 3), '[]', 'nobody else does');
select lives_ok($$select pg_temp.erases(3, 100)$$, 'who was taken out erases what is kept of them');
select is(pg_temp.reads(1, 3), '[]', 'and no name is read any more');

select is(public.deskilo_schema_version() >= 1608, true, 'the schema carries this step');

select * from finish();
rollback;
