-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4640 (1101): a billing customer's accesses and links say who they are. Whoever reads the business's customers reads
-- each grant with the name of the account that accepted it (nothing while it waits) and each link with the name of the
-- business that confirmed it (nothing while asked); nothing else of the account or the business. A member without the
-- right reads nothing. Rolled back.
begin;
select plan(8);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00004640' || lpad(n::text, 4, '0'))::uuid;
$$;
-- as person n: the text of a scalar, or the refusal's state
create function pg_temp.q(n int, p_sql text) returns text language plpgsql as $f$
declare v text;
begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(n), 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  execute p_sql into v;
  execute 'reset role';
  return coalesce(v, 'null');
exception when sqlstate 'DKN01' or sqlstate '42501' then
  execute 'reset role';
  return 'ERR ' || sqlstate;
end $f$;

-- 1 the seller's owner, 2 a member without a finance right, 3 the account that accepted, 4 the owner of the business
-- the customer is linked to, 5 the owner of a business only asked
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'names4640-' || n || '@example.test', '', now(), now(), now()
  from generate_series(1, 5) n;
update public.profiles set first_name = 'Mara', last_name = 'Lenz', company = '' where id = pg_temp.u(3);
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by) values
  (pg_temp.u(101), 'Seller 4640', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1)),
  (pg_temp.u(102), 'Nordlicht GmbH', 'DE', 'EUR', 'Europe/Berlin', pg_temp.u(4)),
  (pg_temp.u(103), 'Asked only SARL', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(5));
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active', '2026-01-01');
insert into public.members (id, workspace_id, user_id, status, origin, subscription_pct, overage_policy) values
  (pg_temp.u(203), pg_temp.u(101), null, 'customer', 'delegated', 0, 'blocked');
-- a grant that waits, and one the account accepted
insert into public.billing_access_grants (workspace_id, financial_subject_id, request_id, inviter_user_id, invited_at) values
  (pg_temp.u(101), pg_temp.u(203), pg_temp.u(901), pg_temp.u(1), now() - interval '1 day');
insert into public.billing_access_grants (workspace_id, financial_subject_id, request_id, inviter_user_id, invited_at,
                                          principal_user_id, accepted_at) values
  (pg_temp.u(101), pg_temp.u(203), pg_temp.u(902), pg_temp.u(1), now() - interval '2 days', pg_temp.u(3), now() - interval '1 day');
-- a link the business confirmed, and one only asked
insert into public.billing_party_links (workspace_id, member_id, target_workspace_id, state, request_id, requested_at, decided_at) values
  (pg_temp.u(101), pg_temp.u(203), pg_temp.u(102), 'confirmed', pg_temp.u(903), now() - interval '2 days', now() - interval '1 day'),
  (pg_temp.u(101), pg_temp.u(203), pg_temp.u(103), 'requested', pg_temp.u(904), now() - interval '1 day', null);

create temp table grants as
  select pg_temp.q(1, format('select public.billing_access_grants_v1(%L, %L)::text', pg_temp.u(101), pg_temp.u(203)))::jsonb a;
create temp table links as
  select pg_temp.q(1, format('select public.billing_party_links_v1(%L)::text', pg_temp.u(101)))::jsonb a;

select is((select jsonb_array_length(a) from grants), 2, 'the owner reads the customer''s two grants');
select is((select a -> 1 ->> 'account' from grants), 'Mara LENZ', 'the accepted grant names the account that accepted it, as the app writes a name');
select ok((select a -> 0 -> 'account' = 'null'::jsonb from grants), 'a grant that waits names nobody');
select is((select array_agg(k order by k) from grants, jsonb_object_keys(a -> 1) k),
          array['accepted_at', 'account', 'expires_at', 'financial_subject_id', 'id', 'invited_at', 'revoke_reason', 'revoked_at'],
          'nothing else of the account is read (no email)');
select is((select string_agg(coalesce(e ->> 'business', '-'), ' | ' order by e ->> 'requested_at') from links, jsonb_array_elements(a) e),
          'Nordlicht GmbH | -', 'the confirmed link names the business; the asked one names nothing');
select is(pg_temp.q(2, format('select public.billing_access_grants_v1(%L, %L)::text', pg_temp.u(101), pg_temp.u(203))),
          'ERR DKN01', 'a member without the right reads no grant');
select is(pg_temp.q(2, format('select public.billing_party_links_v1(%L)::text', pg_temp.u(101))),
          'ERR DKN01', 'nor any link');
select is(pg_temp.q(4, format('select public.billing_party_links_v1(%L)::text', pg_temp.u(101))),
          'ERR DKN01', 'the linked business does not read the seller''s links through this');

select * from finish();
rollback;
