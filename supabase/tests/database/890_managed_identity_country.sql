-- SPDX-License-Identifier: AGPL-3.0-or-later
-- A managed identity's country goes through the country rule.
--   * Claiming: a managed profile holding `fr` gives the person's profile FR; one holding `ZZ` (stored before the rule)
--     gives an empty country and the join still succeeds; one holding no country leaves the profile's empty.
--   * Saving: creating or updating a managed profile, or writing its identity directly, refuses `ZZ` with DKX08 and
--     writes nothing; `fr` is accepted. An identity that already held `ZZ` still saves when its country is not changed.
-- Rolled back.
begin;
select plan(17);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00005363' || lpad(n::text, 4, '0'))::uuid;
$$;
-- [p_sql] as the user [n]; the SQLSTATE of its refusal, or 'written' when it was not refused
create function pg_temp.door(n int, p_sql text) returns text language plpgsql as $f$
declare v text := 'written';
begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  execute 'set local role authenticated';
  begin
    execute p_sql;
  exception when others then
    v := sqlstate;
  end;
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  return v;
end $f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

-- the owner (1) and three people who each claim one managed profile (2: fr, 3: ZZ, 4: none)
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'managed-country-' || n || '@example.test', '', now(), now(), now()
  from generate_series(1, 4) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, default_locale, created_by, environment, feature_flags) values
  (pg_temp.u(101), 'Managed country 5363', 'FR', 'EUR', 'Europe/Paris', 'fr', pg_temp.u(1), 'prod',
   '{"membersDirectory": true, "managedProfiles": true}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01');
-- managed profiles: 202 fr, 203 ZZ, 204 none (each claimed), 205 saved through the commands, 206 an old ZZ resaved
insert into public.members (id, workspace_id, user_id, status, joined_at, managed_name, origin)
select pg_temp.u(200 + n), pg_temp.u(101), null, 'active', '2026-01-01', 'Managed ' || n, 'delegated'
  from generate_series(2, 6) n;
insert into public.managed_identities (member_id, workspace_id, identity) values
  (pg_temp.u(202), pg_temp.u(101), '{"last_name": "Fr", "city": "Sète", "country_code": "fr"}'),
  (pg_temp.u(204), pg_temp.u(101), '{"last_name": "None", "city": "Agde"}'),
  (pg_temp.u(205), pg_temp.u(101), '{"last_name": "Saved", "country_code": "DE"}');
-- a code no list holds, stored before the rule: only a write that skips the check can hold it now
alter table public.managed_identities disable trigger managed_identity_country_known;
insert into public.managed_identities (member_id, workspace_id, identity) values
  (pg_temp.u(203), pg_temp.u(101), '{"last_name": "Zz", "city": "Nowhere", "country_code": "ZZ"}'),
  (pg_temp.u(206), pg_temp.u(101), '{"last_name": "Old", "country_code": "ZZ"}');
alter table public.managed_identities enable trigger managed_identity_country_known;
insert into public.invitations (workspace_id, code, is_admin, created_by, expires_at, member_id)
select pg_temp.u(101), 'MC5363' || n, false, pg_temp.u(1), now() + interval '1 day', pg_temp.u(200 + n)
  from generate_series(2, 4) n;

-- ── claiming ──
select is(pg_temp.door(2, 'select public.join_workspace(''MC53632'')'), 'written', 'a managed profile holding fr is claimed');
select is((select country_code from public.profiles where id = pg_temp.u(2)), 'FR', 'and its person''s profile names FR');
select is(pg_temp.door(3, 'select public.join_workspace(''MC53633'')'), 'written',
  'a managed profile holding ZZ, which no list holds, is still claimed');
select is((select user_id from public.members where id = pg_temp.u(203)), pg_temp.u(3), 'the claimed profile is its person''s');
select is((select country_code from public.profiles where id = pg_temp.u(3)), '',
  'the unknown country is dropped: the profile''s country stays empty');
select is((select city from public.profiles where id = pg_temp.u(3)), 'Nowhere', 'the rest of the address is still carried');
select is(pg_temp.door(4, 'select public.join_workspace(''MC53634'')'), 'written', 'a managed profile without a country is claimed');
select is((select country_code from public.profiles where id = pg_temp.u(4)), '', 'and the profile''s country stays empty');
select is(pg_temp.door(4, 'select public.join_workspace(''MC53632'')'), 'DKH01',
  'an invitation already used cannot be used again, and the refusal carries its code');

-- ── saving ──
select is(pg_temp.door(1, format('select public.update_managed_identity(%L, %L::jsonb)', pg_temp.u(205),
    '{"last_name": "Saved", "country_code": "ZZ"}')), 'DKX08', 'updating a managed identity to ZZ is refused with DKX08');
select is((select identity ->> 'country_code' from public.managed_identities where member_id = pg_temp.u(205)), 'DE',
  'and its stored country is unchanged');
select is(pg_temp.door(1, format('select public.update_managed_identity(%L, %L::jsonb)', pg_temp.u(205),
    '{"last_name": "Saved", "country_code": "fr"}')), 'written', 'updating it to fr is accepted');
select is((select upper(identity ->> 'country_code') from public.managed_identities where member_id = pg_temp.u(205)), 'FR',
  'and it names France');
select is(pg_temp.door(1, format('select public.create_managed_member(%L, %L::jsonb)', pg_temp.u(101),
    '{"last_name": "Refused", "country_code": "ZZ"}')), 'DKX08', 'creating a managed profile holding ZZ is refused with DKX08');
select is(pg_temp.door(1, format('select public.create_managed_member(%L, %L::jsonb)', pg_temp.u(101),
    '{"last_name": "Accepted", "country_code": "fr"}')), 'written', 'creating one holding fr is accepted');
select is(pg_temp.door(1, format('select public.update_managed_identity(%L, %L::jsonb)', pg_temp.u(206),
    '{"last_name": "Old", "first_name": "Still", "country_code": "ZZ"}')), 'written',
  'an identity that held ZZ before the rule still saves its other fields when its country is not changed');
select throws_ok(format('insert into public.managed_identities (member_id, workspace_id, identity) values (%L, %L, %L::jsonb)',
    pg_temp.u(204), pg_temp.u(101), '{"last_name": "Direct", "country_code": "ZZ"}'),
  'DKX08', null, 'a direct write of ZZ is refused too');

select * from finish();
rollback;
