-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4168 leaf 1 (1048): a billing customer linked to the business it is. The seller (who manages its billing customers)
-- asks; an admin of the business asked confirms or refuses; either side revokes. Replays by request id answer the same
-- row; a request id used for another link, a link to the seller itself or to no business, an unknown customer, a stranger
-- and an assistant are refused. The business asked reads the asking business's name and the customer's display name and
-- nothing else of the seller. A new request after a refusal is a new row. A link -- requested, confirmed, refused or
-- revoked -- grants nothing. Both exports carry the links; a link goes with its customer. Rolled back.
begin;
select plan(31);

create or replace function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select format('00000000-0000-4000-8000-%s', lpad(n::text, 12, '0'))::uuid
$f$;
-- a statement as user n (an assistant acting for them when p_client): its answer, or ERR and the code
create or replace function pg_temp.as_user(n int, p_sql text, p_client boolean default false) returns text language plpgsql as $f$
declare v text;
begin
  perform set_config('request.jwt.claims', (jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')
    || case when p_client then '{"client_id": "assistant-4168"}'::jsonb else '{}'::jsonb end)::text, true);
  set local role authenticated;
  begin
    execute p_sql into v;
  exception when others then
    v := 'ERR ' || sqlstate;
  end;
  reset role;
  perform set_config('request.jwt.claims', '', true);
  return v;
end $f$;
create or replace function pg_temp.ask(n int, p_member int, p_target int, p_req int, p_client boolean default false) returns text language sql as $f$
  select pg_temp.as_user(n, format('select public.request_billing_party_link_v1(%L, %L, %L, %L)::text',
    pg_temp.u(101), pg_temp.u(p_member), pg_temp.u(p_target), pg_temp.u(p_req)), p_client)
$f$;
create or replace function pg_temp.decide(n int, p_link uuid, p_accept boolean) returns text language sql as $f$
  select pg_temp.as_user(n, format('select public.decide_billing_party_link_v1(%L, %L)::text', p_link, p_accept))
$f$;
create or replace function pg_temp.j(p text) returns jsonb language sql immutable as $f$
  select case when p like '{%' or p like '[%' then p::jsonb else jsonb_build_object('error', p) end
$f$;
grant execute on all functions in schema pg_temp to authenticated;

-- the seller (101: owner 1, a coworker 4), the business asked (102: owner 2, a plain member 3), another business (103)
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'link4168-' || n || '@deskilo.test', '',
       now(), now(), now() from generate_series(1, 4) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions) values
  (pg_temp.u(101), 'Kessler Conseil', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"invoicing": true, "billingCustomers": true}', '{}'),
  (pg_temp.u(102), 'Lindner Beratung', 'DE', 'EUR', 'Europe/Berlin', pg_temp.u(2), '{}', '{}'),
  (pg_temp.u(103), 'Elsewhere', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(2), '{}', '{}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active'),
  (pg_temp.u(204), pg_temp.u(101), pg_temp.u(4), false, false, 'active'),
  (pg_temp.u(202), pg_temp.u(102), pg_temp.u(2), true, true, 'active'),
  (pg_temp.u(203), pg_temp.u(102), pg_temp.u(3), false, false, 'active');
-- the seller's billing customers: Lindner Beratung (a company) and Chiara (a person)
insert into public.members (id, workspace_id, user_id, is_admin, status, origin, subscription_pct, overage_policy) values
  (pg_temp.u(301), pg_temp.u(101), null, false, 'customer', 'delegated', 0, 'blocked'),
  (pg_temp.u(302), pg_temp.u(101), null, false, 'customer', 'delegated', 0, 'blocked');
insert into public.billing_parties (member_id, workspace_id, company) values (pg_temp.u(301), pg_temp.u(101), 'Lindner Beratung GmbH');
insert into public.billing_parties (member_id, workspace_id, first_name, last_name) values (pg_temp.u(302), pg_temp.u(101), 'Chiara', 'Rossi');

-- ── asking ──
select set_config('t.a', pg_temp.ask(1, 301, 102, 901), false);
select is(pg_temp.j(current_setting('t.a')) ->> 'state', 'requested', 'the seller asks to link Lindner Beratung to the business it is');
select is(pg_temp.j(pg_temp.ask(1, 301, 102, 901)) ->> 'link_id', pg_temp.j(current_setting('t.a')) ->> 'link_id',
  'the same request again answers the same link');
select is(pg_temp.ask(1, 302, 102, 901), 'ERR DKU07', 'a request id used for another link is refused');
select is(pg_temp.ask(4, 302, 102, 902), 'ERR DKN01', 'a coworker who does not manage the billing customers cannot ask');
select is(pg_temp.ask(1, 302, 102, 903, true), 'ERR DKN01', 'an assistant acting for the owner cannot ask');
select is(pg_temp.ask(1, 302, 101, 904), 'ERR DKU06', 'a customer is not linked to the seller itself');
select is(pg_temp.ask(1, 201, 102, 905), 'ERR DKU04', 'a member who is no billing customer is refused');

-- ── what the business asked reads ──
select is((select jsonb_object_keys(e) from jsonb_array_elements(pg_temp.j(pg_temp.as_user(2, format(
             'select public.billing_party_links_asked_v1(%L)::text', pg_temp.u(102))))) e
            order by 1 limit 1), 'customer', 'the business asked reads its requests');
select is((select string_agg(k, ',' order by k) from jsonb_array_elements(pg_temp.j(pg_temp.as_user(2, format(
             'select public.billing_party_links_asked_v1(%L)::text', pg_temp.u(102))))) e, jsonb_object_keys(e) k),
  'customer,decided_at,link_id,requested_at,revoked_at,seller,state',
  'and only the asking business''s name, the customer''s display name, the state and the dates: no member ids');
select is((pg_temp.j(pg_temp.as_user(2, format('select public.billing_party_links_asked_v1(%L)::text', pg_temp.u(102)))) -> 0 ->> 'seller')
          || ' / ' || (pg_temp.j(pg_temp.as_user(2, format('select public.billing_party_links_asked_v1(%L)::text', pg_temp.u(102)))) -> 0 ->> 'customer'),
  'Kessler Conseil / Lindner Beratung GmbH', 'named as the seller calls them');
select is(pg_temp.as_user(3, format('select public.billing_party_links_asked_v1(%L)::text', pg_temp.u(102))), 'ERR DKN01',
  'a plain member of the business asked reads nothing');

-- ── deciding ──
select set_config('t.l', pg_temp.j(current_setting('t.a')) ->> 'link_id', false);
select is(pg_temp.decide(1, current_setting('t.l')::uuid, true), 'ERR DKU04', 'the seller cannot decide its own request');
select is(pg_temp.j(pg_temp.decide(2, current_setting('t.l')::uuid, false)) ->> 'state', 'refused', 'the business asked refuses');
select is(pg_temp.j(pg_temp.decide(2, current_setting('t.l')::uuid, false)) ->> 'replayed', 'true', 'the same refusal again is the same answer');
select is(pg_temp.decide(2, current_setting('t.l')::uuid, true), 'ERR DKD01', 'a refused link is not confirmed later');
select set_config('t.b', pg_temp.ask(1, 301, 102, 906), false);
select ok(pg_temp.j(current_setting('t.b')) ->> 'link_id' <> current_setting('t.l') and pg_temp.j(current_setting('t.b')) ->> 'state' = 'requested',
  'a new request after a refusal is a new row');
select is(pg_temp.j(pg_temp.decide(2, (pg_temp.j(current_setting('t.b')) ->> 'link_id')::uuid, true)) ->> 'state', 'confirmed',
  'the business asked confirms the new request');

-- ── a link grants nothing ──
select is(pg_temp.as_user(2, format('select count(*)::text from public.billing_parties where workspace_id = %L', pg_temp.u(101))), '0',
  'a confirmed link lets the business asked read none of the seller''s billing customers');
select is(left(pg_temp.as_user(2, format('select public.export_workspace_records(%L)::text', pg_temp.u(101))), 9), 'ERR DKN01',
  'nor the seller''s records');
select is(pg_temp.as_user(2, format('select count(*)::text from public.billing_party_links where workspace_id = %L', pg_temp.u(101))), '0',
  'nor the seller''s rows of the links themselves');

-- ── revoking ──
select is(pg_temp.j(pg_temp.as_user(2, format('select public.revoke_billing_party_link_v1(%L)::text', pg_temp.j(current_setting('t.b')) ->> 'link_id'))) ->> 'state',
  'revoked', 'the business asked revokes the link');
select is(pg_temp.j(pg_temp.as_user(1, format('select public.revoke_billing_party_link_v1(%L)::text', pg_temp.j(current_setting('t.b')) ->> 'link_id'))) ->> 'replayed',
  'true', 'revoked again, it is the same answer');
select is(pg_temp.as_user(2, format('select count(*)::text from public.billing_parties where workspace_id = %L', pg_temp.u(101))), '0',
  'a refused or revoked link grants nothing either');

-- ── who of the business asked decided: its own record, not the seller's ──
select is((select count(*)::int from information_schema.columns
            where table_schema = 'public' and table_name = 'billing_party_links' and column_name in ('decided_by')), 0,
  'the seller''s link row holds no member of the business asked');
select is(pg_temp.as_user(2, format('select count(*)::text from public.billing_party_link_decisions where decided_by = %L', pg_temp.u(202))), '2',
  'the business asked reads who of it decided its two links');
select is(pg_temp.as_user(1, 'select count(*)::text from public.billing_party_link_decisions'), '0',
  'the seller reads none of it');

-- ── the exports ──
-- a request still open: in the seller's export, not in the export of the business asked
select ok(pg_temp.ask(1, 302, 102, 907) like '{%', 'the seller asks again, for Chiara');
select is((select jsonb_array_length(t -> 'rows') from jsonb_array_elements(pg_temp.j(pg_temp.as_user(1, format(
             'select public.export_workspace_records(%L)::text', pg_temp.u(101))))) t where t ->> 'table' = 'billing_party_links'), 3,
  'the seller''s export carries its three link rows');
select is((select (t -> 'columns')::text || ' ' || (t -> 'rows' -> 0 ->> 0) || ' ' || jsonb_array_length(t -> 'rows')
             from jsonb_array_elements(pg_temp.j(pg_temp.as_user(2, format('select public.export_workspace_records(%L)::text', pg_temp.u(102))))) t
            where t ->> 'table' = 'billing_party_links_as_target'),
  '["seller", "state", "requested_at", "decided_at", "revoked_at"] Kessler Conseil 2',
  'the business asked exports the two links it decided: the seller''s name, the state and the dates, no member ids; the open request is not');

-- ── erasure: a member of the business asked who goes leaves the decision, without its name ──
-- (another owner first: the last owner of a business is never removed)
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values (pg_temp.u(5), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'link4168-5@deskilo.test', '', now(), now(), now());
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values (pg_temp.u(205), pg_temp.u(102), pg_temp.u(5), true, true, 'active');
-- (from 1049 on the owner is also the actor of the link notices; an event keeps its actor, so they go first)
delete from public.events where workspace_id = pg_temp.u(102) and type = 'billing_party_link_requested';
delete from public.members where id = pg_temp.u(202);
select is((select count(*)::text || ':' || count(decided_by)::text || ':' || count(revoked_by)::text
             from public.billing_party_link_decisions where workspace_id = pg_temp.u(102)), '2:0:0',
  'a decider who is removed is no longer named: the two decisions stay, decided_by and revoked_by are cleared');

-- ── erasure: a link goes with its billing customer ──
delete from public.members where id = pg_temp.u(301);
select is((select count(*)::int from public.billing_party_links where member_id = pg_temp.u(301)), 0, 'a link goes with its billing customer');

select * from finish();
rollback;
