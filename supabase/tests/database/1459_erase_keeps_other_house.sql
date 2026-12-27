-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Somebody erases their data in one business. The profile is cleared when nothing else needs it: no membership that is active,
-- paused or waiting, and no live access to invoices. Else it stays, and the question says before what it stays for.
begin;
select plan(35);

create function pg_temp.u(n int) returns uuid language sql as $$
  select ('00000000-0000-4000-8000-00011459' || lpad(n::text, 4, '0'))::uuid;
$$;
-- 1 owns A, 2 owns B; the others are members of A, and 3 paused, 4 waiting, 5 active, 6 with access to invoices, 7 left, 8 nothing at B
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'house-' || n || '@example.test', '', now(), now(), now()
  from generate_series(1, 9) n;
update public.profiles set display_name = 'Lea', first_name = 'Lea', last_name = 'Blanc', street = '2 rue Basse', city = 'Lyon', country_code = 'FR', vat_id = 'FR12345678901'
 where id in (select pg_temp.u(n) from generate_series(3, 8) n);
insert into public.profile_birthdays (user_id, birthday) select pg_temp.u(n), '1990-05-04' from generate_series(3, 8) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags) values
  (pg_temp.u(101), 'House A', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"billingCustomers": true}'),
  (pg_temp.u(102), 'House B', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(2), '{"billingCustomers": true}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active'), (pg_temp.u(302), pg_temp.u(102), pg_temp.u(2), true, true, 'active');
insert into public.members (id, workspace_id, user_id, status) select pg_temp.u(200 + n), pg_temp.u(101), pg_temp.u(n), 'active' from generate_series(3, 8) n;
insert into public.members (id, workspace_id, user_id, status)
select pg_temp.u(300 + n), pg_temp.u(102), pg_temp.u(n), s from (values (3, 'paused'), (4, 'pending'), (5, 'active'), (7, 'exited')) x(n, s);
-- 401 a customer of B whose invoices 6 reads; 208, the record of 8 itself at A, is read by 8 through an access as well
insert into public.members (id, workspace_id, status) values (pg_temp.u(401), pg_temp.u(102), 'customer');
insert into public.billing_parties (member_id, workspace_id, last_name, country_code) values (pg_temp.u(401), pg_temp.u(102), 'Client', 'FR');
insert into public.billing_access_grants (id, workspace_id, financial_subject_id, request_id, inviter_user_id, principal_user_id, accepted_at) values
  (pg_temp.u(501), pg_temp.u(102), pg_temp.u(401), pg_temp.u(601), pg_temp.u(2), pg_temp.u(6), now()),
  (pg_temp.u(502), pg_temp.u(101), pg_temp.u(208), pg_temp.u(602), pg_temp.u(1), pg_temp.u(8), now());

-- One call as somebody: the answer, or the code.
create function pg_temp.q(n int, p_sql text) returns jsonb language plpgsql as $$
declare v jsonb; begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(n), 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', pg_temp.u(n)::text, true);
  execute p_sql into v; return v;
exception when others then return jsonb_build_object('code', sqlstate);
end $$;
create function pg_temp.preview(n int, w int default 101) returns jsonb language sql as $$
  select pg_temp.q(n, format('select public.preview_my_erasure(%L)', pg_temp.u(w)));
$$;
create function pg_temp.erases(n int, w int default 101) returns jsonb language sql as $$
  select pg_temp.q(n, format('select ''"done"''::jsonb from public.erase_my_membership(%L)', pg_temp.u(w)));
$$;
-- What the preview says of the profile: how many are removed, and what it is kept for.
create function pg_temp.said(p jsonb) returns jsonb language sql as $$
  select jsonb_build_object('removed', (select x -> 'count' from jsonb_array_elements(p -> 'removed') x where x ->> 'store' = 'profile'),
                            'kept_for', (select x -> 'kept_for' from jsonb_array_elements(p -> 'retained') x where x ->> 'store' = 'profile'));
$$;
create function pg_temp.profile(n int) returns text language sql as $$
  select concat_ws('/', first_name, last_name, street, vat_id, (select count(*) from public.profile_birthdays b where b.user_id = p.id)) from public.profiles p where p.id = pg_temp.u(n);
$$;
create function pg_temp.status(m int) returns text language sql as $$ select status from public.members where id = pg_temp.u(m); $$;

-- paused at B
select is(pg_temp.said(pg_temp.preview(3)), '{"removed": 0, "kept_for": [{"why": "paused", "business": "House B"}]}'::jsonb, 'the question names the business where the membership is paused');
select is(pg_temp.erases(3), '"done"'::jsonb, 'the person erases at A');
select is(pg_temp.profile(3), 'Lea/Blanc/2 rue Basse/FR12345678901/1', 'paused at B, erased at A: B still has name and address');
select is(pg_temp.status(203), 'exited', 'A has let them go');
select is(pg_temp.status(303), 'paused', 'B is not touched');
select is(pg_temp.said(pg_temp.preview(3, 102)), '{"removed": 1, "kept_for": null}'::jsonb, 'at B, their last one, the profile would go');
select is(pg_temp.erases(3, 102), '"done"'::jsonb, 'a paused membership can be erased as well');
select is(pg_temp.profile(3), '////0', 'and the last one clears the profile');

-- waiting at B
select is(pg_temp.said(pg_temp.preview(4)), '{"removed": 0, "kept_for": [{"why": "request"}]}'::jsonb, 'a request that waits is said without the name of the business');
select unalike(pg_temp.preview(4)::text, '%House B%', 'that name stands nowhere in the answer');
select is(pg_temp.erases(4), '"done"'::jsonb, 'they erase at A');
select is(pg_temp.profile(4), 'Lea/Blanc/2 rue Basse/FR12345678901/1', 'whoever decides about the request still reads who asks');
select is(pg_temp.erases(4, 102) ->> 'code', 'DKK28', 'a request is no membership to erase');

-- active at B, as before
select is(pg_temp.said(pg_temp.preview(5)), '{"removed": 0, "kept_for": [{"why": "member", "business": "House B"}]}'::jsonb, 'a membership elsewhere is named');
select is(pg_temp.erases(5), '"done"'::jsonb, 'they erase at A');
select is(pg_temp.profile(5), 'Lea/Blanc/2 rue Basse/FR12345678901/1', 'the profile stays, as before');
select is(pg_temp.erases(5, 102), '"done"'::jsonb, 'they erase at B too');
select is(pg_temp.profile(5), '////0', 'then it goes');

-- an access to invoices
select is(pg_temp.said(pg_temp.preview(6)), '{"removed": 0, "kept_for": [{"why": "invoices"}]}'::jsonb, 'an access to invoices is said, without the business');
select unalike(pg_temp.preview(6)::text, '%House B%', 'its name stands nowhere in the answer');
select is(pg_temp.erases(6), '"done"'::jsonb, 'they erase at A');
select is(pg_temp.profile(6), 'Lea/Blanc/2 rue Basse/FR12345678901/1', 'the profile stays for the access');
select is((select revoked_at from public.billing_access_grants where id = pg_temp.u(501)), null, 'the access goes on');

-- nothing left that needs it: cleared, as before
select is(pg_temp.said(pg_temp.preview(7)), '{"removed": 1, "kept_for": null}'::jsonb, 'a membership that ended needs nothing');
select is(pg_temp.erases(7), '"done"'::jsonb, 'they erase at A');
select is(pg_temp.profile(7), '////0', 'the profile is cleared');
select is(pg_temp.said(pg_temp.preview(8)), '{"removed": 1, "kept_for": null}'::jsonb, 'an access to the own record, which ends with the erasure, does not count');
select is(pg_temp.erases(8), '"done"'::jsonb, 'they erase at A');
select is(pg_temp.profile(8), '////0', 'the profile of whose only business it was is cleared with the birthday');
select isnt((select revoked_at from public.billing_access_grants where id = pg_temp.u(502)), null, 'and that access ended');

-- refused
select is(pg_temp.erases(8), '{"code": "DKK28"}'::jsonb, 'who has left does not erase twice');
select is(pg_temp.erases(1), '{"code": "DKN01"}'::jsonb, 'an owner hands over first');
select is(pg_temp.erases(9), '{"code": "DKK28"}'::jsonb, 'somebody who is no member');
select is(pg_temp.preview(9), '{"code": "DKK28"}'::jsonb, 'and is told nothing');
select is(has_function_privilege('authenticated', 'public.profile_needs(uuid,uuid)', 'execute'), false, 'what a profile is needed for is asked through the preview only');
select * from finish();
rollback;
