-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4168 leaf 2 (1049): the business asked is told of a link request. One inbox event in the business asked, its owner
-- the actor and the subject, carrying the link's id and nothing of the seller; a replay
-- tells nothing more; the seller is told nothing. Those who manage the members read it, a plain member does not. The
-- notice ends when the link is refused, confirmed or revoked; a new request after a refusal is told again. A business
-- with no active owner is told nothing. Nobody decides the event; the owner's own export carries it, the link only. Rolled back.
begin;
select plan(21);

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


create or replace function pg_temp.notices(p_ws int) returns jsonb language sql as $f$
  select coalesce(jsonb_agg(to_jsonb(e) order by e.created_at, e.id), '[]') from public.events e
   where e.workspace_id = pg_temp.u(p_ws) and e.type = 'billing_party_link_requested'
$f$;
-- the notice of the link a request (its answer in setting k) made
create or replace function pg_temp.notice_of(k text) returns jsonb language sql as $f$
  select to_jsonb(e) from public.events e
   where e.type = 'billing_party_link_requested' and e.payload ->> 'link' = pg_temp.j(current_setting(k)) ->> 'link_id'
$f$;
create or replace function pg_temp.seen_by(n int, p_ws int) returns text language sql as $f$
  select pg_temp.as_user(n, format('select count(*)::text from public.events where workspace_id = %L and type = %L',
    pg_temp.u(p_ws), 'billing_party_link_requested'))
$f$;

-- the whole refusal of a request as user n: its code, words, detail and hint
create or replace function pg_temp.refusal(n int, p_target uuid, p_req int) returns text language plpgsql as $f$
declare v text; c text; m text; d text; h text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  set local role authenticated;
  begin
    execute format('select public.request_billing_party_link_v1(%L, %L, %L, %L)::text',
      pg_temp.u(101), pg_temp.u(302), p_target, pg_temp.u(p_req)) into v;
    v := 'ANSWERED';
  exception when others then
    get stacked diagnostics c = returned_sqlstate, m = message_text, d = pg_exception_detail, h = pg_exception_hint;
    v := concat_ws(' | ', c, m, d, h);
  end;
  reset role;
  perform set_config('request.jwt.claims', '', true);
  return v;
end $f$;
grant execute on function pg_temp.refusal(int, uuid, int) to authenticated;

-- ── a request tells the business asked ──
select set_config('t.a', pg_temp.ask(1, 301, 102, 901), false);
select is(jsonb_array_length(pg_temp.notices(102)), 1, 'a link request tells the business asked once');
select is(pg_temp.notices(102) -> 0 ->> 'actor_member_id', pg_temp.u(202)::text, 'its owner is the actor');
select is(pg_temp.notices(102) -> 0 ->> 'subject_member_id', pg_temp.u(202)::text, 'and the subject');
select is(pg_temp.notices(102) -> 0 -> 'payload',
  jsonb_build_object('link', pg_temp.j(current_setting('t.a')) ->> 'link_id'),
  'it carries the link only: who asks, and for which customer, is read by an admin through the reader');
select is(pg_temp.notices(102) -> 0 ->> 'status', 'applied', 'it is a notice: nothing waits on it');
select is(public.event_type_waits_for_decision('billing_party_link_requested'), false, 'nobody decides the event itself');
select is(pg_temp.ask(1, 301, 102, 901) is not null, true, 'the same request again');
select is(jsonb_array_length(pg_temp.notices(102)), 1, 'tells nothing more');
select is(jsonb_array_length(pg_temp.notices(101)), 0, 'the asking business is told nothing');

-- ── who reads it ──
select is(pg_temp.seen_by(2, 102), '1', 'the owner of the business asked reads the notice');
select is(pg_temp.seen_by(3, 102), '0', 'a plain member does not');
select is((select e -> 'payload' from jsonb_array_elements(pg_temp.j(pg_temp.as_user(2, format(
             'select public.export_my_data(%L)::text', pg_temp.u(102)))) -> 'events') e
            where e ->> 'type' = 'billing_party_link_requested'),
  jsonb_build_object('link', pg_temp.j(current_setting('t.a')) ->> 'link_id'),
  'the owner''s own export carries the notice as an event they are the actor of: the link only');

-- ── it ends with the decision ──
select pg_temp.decide(2, (pg_temp.j(current_setting('t.a')) ->> 'link_id')::uuid, false);
select is(pg_temp.notice_of('t.a') -> 'payload' ->> 'ended', 'refused', 'a refusal ends the notice');
select set_config('t.b', pg_temp.ask(1, 301, 102, 906), false);
select is(jsonb_array_length(pg_temp.notices(102)), 2, 'a new request after a refusal is told again');
select pg_temp.decide(2, (pg_temp.j(current_setting('t.b')) ->> 'link_id')::uuid, true);
select is(pg_temp.notice_of('t.b') -> 'payload' ->> 'ended', 'confirmed', 'a confirmation ends it');
select pg_temp.as_user(1, format('select public.revoke_billing_party_link_v1(%L)::text', pg_temp.j(current_setting('t.b')) ->> 'link_id'));
select is(jsonb_array_length(pg_temp.notices(102)), 2, 'ending a confirmed link tells nothing more');
select set_config('t.c', pg_temp.ask(1, 302, 102, 907), false);
select pg_temp.as_user(1, format('select public.revoke_billing_party_link_v1(%L)::text', pg_temp.j(current_setting('t.c')) ->> 'link_id'));
select is(pg_temp.notice_of('t.c') -> 'payload' ->> 'ended', 'revoked', 'a request the seller withdraws ends its notice');

-- ── an id does not tell whether a business exists ──
select is(pg_temp.refusal(1, '7b0c8a52-4d3e-4f6a-9c1b-2e5d8f7a6c40'::uuid, 909) like 'DKU06 | %', true,
  'an id of no business is refused with DKU06');
select is(pg_temp.refusal(1, pg_temp.u(101), 910), pg_temp.refusal(1, '7b0c8a52-4d3e-4f6a-9c1b-2e5d8f7a6c40'::uuid, 911),
  'a business that exists but cannot be asked (the seller itself) is refused with the same code, words, detail and hint');

-- ── nobody to tell ──
select is(pg_temp.j(pg_temp.ask(1, 302, 103, 908)) ->> 'state', 'requested', 'a business with no active owner can be asked');
select is(jsonb_array_length(pg_temp.notices(103)), 0, 'and is told nothing');

select * from finish();
rollback;
