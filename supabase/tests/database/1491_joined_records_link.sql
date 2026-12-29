-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Two records of one customer are joined: the connection with a business on another server, or the open invitation to one, goes to
-- the record that stays, and back when the two are separated. Where both have one, the joining is refused. Rolled back.
begin;
select plan(12);
create function pg_temp.u(n int) returns uuid language sql as $$
  select ('00000000-0000-4000-8000-00001489' || lpad(n::text, 4, '0'))::uuid;
$$;
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values (pg_temp.u(1), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'join-link@example.test', '', now(), now(), now());
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags)
values (pg_temp.u(101), 'Links', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"billingCustomers": true, "invoicing": true, "standaloneInvoicing": true}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active');
-- 301 and 302: a connection on the one that goes; 311 and 312: an invitation; 321 and 322: both have one
insert into public.members (id, workspace_id, status) select pg_temp.u(n), pg_temp.u(101), 'customer' from unnest(array[301, 302, 311, 312, 321, 322]) n;
insert into public.billing_parties (member_id, workspace_id, first_name, last_name, country_code)
select pg_temp.u(n), pg_temp.u(101), 'Sophie', 'Martin', 'FR' from unnest(array[301, 302, 311, 312, 321, 322]) n;
insert into public.remote_business_links (link_id, workspace_id, inviting, side, member_id, state, peer_origin, agreed_at, active_at)
select pg_temp.u(500 + n), pg_temp.u(101), true, 'seller', pg_temp.u(n), 'active', 'https://b.example.org', now(), now() from unnest(array[302, 321]) n;
insert into public.remote_link_invitations (workspace_id, link_id, generation, side, member_id, request_id, expires_at)
select pg_temp.u(101), pg_temp.u(500 + n), 1, 'seller', pg_temp.u(n), pg_temp.u(700 + n), now() + interval '1 day' from unnest(array[312, 322]) n;
-- One call as the owner.
create function pg_temp.q(p_sql text) returns jsonb language plpgsql as $$
declare v jsonb; v_detail text; begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(1), 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', pg_temp.u(1)::text, true);
  execute p_sql into v; return v;
exception when others then get stacked diagnostics v_detail = pg_exception_detail;
  return jsonb_build_object('code', sqlstate, 'detail', v_detail, 'said', sqlerrm);
end $$;
-- The record [stays] takes in the record [goes].
create function pg_temp.joins(stays int, goes int) returns jsonb language sql as $$
  select pg_temp.q(format('select public.records_join_v1(%1$L, %2$L, %3$L, public.records_join_preview_v1(%1$L, %2$L, %3$L) -> ''one_stays'' ->> ''revision'', %4$L)',
                          pg_temp.u(101), pg_temp.u(stays), pg_temp.u(goes), gen_random_uuid()));
$$;
create temp table done as select pg_temp.joins(301, 302) as link, pg_temp.joins(311, 312) as invitation;
select is((select link -> 'moves' from done), '{"remote_links": 1}'::jsonb, 'the joining says that a connection moves');
select is((select member_id from public.remote_business_links where link_id = pg_temp.u(802)), pg_temp.u(301), 'and it belongs to the record that stays');
select is((select state from public.remote_business_links where link_id = pg_temp.u(802)), 'active', 'and goes on');
select is((select invitation -> 'moves' from done), '{"remote_invitations": 1}'::jsonb, 'an open invitation moves too');
select is((select member_id from public.remote_link_invitations where link_id = pg_temp.u(812)), pg_temp.u(311), 'so that who opens it is connected with the record that stays');
select is(pg_temp.joins(321, 322) ->> 'detail', '{"reasons": ["both_connected"]}', 'a connection here and an invitation there: refused');
select is(pg_temp.joins(322, 321) ->> 'detail', '{"reasons": ["both_connected"]}', 'whichever of the two stays');
select is((select joined_into from public.members where id = pg_temp.u(322)), null, 'and nothing was joined');
update public.remote_link_invitations set revoked_at = now() where link_id = pg_temp.u(822);
select is(pg_temp.joins(322, 321) -> 'moves', '{"remote_links": 1}'::jsonb, 'with the invitation withdrawn the two are joined');
select is(pg_temp.q(format('select public.records_separate_v1(%L, %L, %L)', pg_temp.u(101), (select link ->> 'id' from done), gen_random_uuid())) ->> 'returned', '1',
          'separated again');
select is((select member_id from public.remote_business_links where link_id = pg_temp.u(802)), pg_temp.u(302), 'the connection is where it was');
update public.remote_link_invitations set used_at = now() where link_id = pg_temp.u(812);
select is(pg_temp.q(format('select public.records_separate_v1(%L, %L, %L)', pg_temp.u(101), (select invitation ->> 'id' from done), gen_random_uuid())) ->> 'detail',
          '{"used": ["remote_link_invitations"]}', 'an invitation somebody used since keeps the two together');
select * from finish();
rollback;
