-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4690 step 3 (1109): a teacher or a supplier linked to the DesKilo business it is. The host asks with the link code the
-- other business gave it (1059's codes); the link names the code's business, the code is used, and the business asked
-- is told once (party_link_requested). Each kind is asked by its own right (manageServices for a teacher,
-- managePurchases for a supplier); an assistant asks for none. An unknown or used code is refused as an unknown business
-- (DKU06); a subject of another business is unknown (DKU04). A replay answers the same link. Only an admin of the
-- business asked decides; the same decision again is the same answer, the other one is DKD01. Either side revokes; the
-- business asked's member is recorded in its own table. The host reads its links of a kind with the business's name
-- once confirmed; the admin asked reads who asks for whom and nothing else. Rolled back.
begin;
select plan(28);

create or replace function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select format('00000000-0000-4000-8000-%s', lpad(n::text, 12, '0'))::uuid
$f$;
create or replace function pg_temp.as_user(n int, p_sql text, p_client boolean default false) returns text language plpgsql as $f$
declare v text;
begin
  perform set_config('request.jwt.claims', (jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')
    || case when p_client then '{"client_id": "assistant-4690"}'::jsonb else '{}'::jsonb end)::text, true);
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
create or replace function pg_temp.j(p text) returns jsonb language sql immutable as $f$
  select case when p like '{%' or p like '[%' then p::jsonb else jsonb_build_object('error', p) end
$f$;
create or replace function pg_temp.code(n int, p_ws int, p_req int) returns text language sql as $f$
  select pg_temp.j(pg_temp.as_user(n, format('select public.make_billing_party_link_code_v1(%L, %L)::text',
    pg_temp.u(p_ws), pg_temp.u(p_req)))) ->> 'code'
$f$;
create or replace function pg_temp.ask(n int, p_kind text, p_subject int, p_code text, p_req int, p_client boolean default false)
returns text language sql as $f$
  select pg_temp.as_user(n, format('select public.request_party_link_v1(%L, %L, %L, %L, %L)::text',
    pg_temp.u(101), p_kind, pg_temp.u(p_subject), p_code, pg_temp.u(p_req)), p_client)
$f$;
create or replace function pg_temp.decide(n int, p_link text, p_accept boolean) returns text language sql as $f$
  select pg_temp.as_user(n, format('select public.decide_party_link_v1(%L, %L)::text', p_link, p_accept))
$f$;
create or replace function pg_temp.revoke_link(n int, p_link text) returns text language sql as $f$
  select pg_temp.as_user(n, format('select public.revoke_party_link_v1(%L)::text', p_link))
$f$;
grant execute on all functions in schema pg_temp to authenticated;

-- the host studio (101: owner 1, a coworker 4 who manages the teachers only), the freelancer's business (102: owner 2,
-- a plain member 3), the supplier's business (103: owner 5)
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'link4690-' || n || '@deskilo.test', '',
       now(), now(), now() from generate_series(1, 5) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, role_permissions) values
  (pg_temp.u(101), 'Studio Soleil', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"member": ["manageServices"]}'),
  (pg_temp.u(102), 'Inès Yoga', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(2), '{}'),
  (pg_temp.u(103), 'Mats & Co', 'DE', 'EUR', 'Europe/Berlin', pg_temp.u(5), '{}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active'),
  (pg_temp.u(204), pg_temp.u(101), pg_temp.u(4), false, false, 'active'),
  (pg_temp.u(202), pg_temp.u(102), pg_temp.u(2), true, true, 'active'),
  (pg_temp.u(203), pg_temp.u(102), pg_temp.u(3), false, false, 'active'),
  (pg_temp.u(205), pg_temp.u(103), pg_temp.u(5), true, true, 'active');
insert into public.session_practitioners (id, workspace_id, display_name) values
  (pg_temp.u(401), pg_temp.u(101), 'Inès'),
  (pg_temp.u(402), pg_temp.u(102), 'Not the host''s');
insert into public.suppliers (id, workspace_id, supplier_number, name) values
  (pg_temp.u(301), pg_temp.u(101), '1', 'Mats & Co');

select set_config('t.c1', pg_temp.code(2, 102, 901), false);
select set_config('t.c2', pg_temp.code(5, 103, 902), false);

-- ── asking ──
select is(pg_temp.ask(1, 'teacher', 401, 'nope-nope0', 801), 'ERR DKU06', 'an unknown code is refused as an unknown business');
select is(pg_temp.ask(1, 'teacher', 402, current_setting('t.c1'), 802), 'ERR DKU04', 'a teacher of another business is unknown');
select is(pg_temp.ask(4, 'supplier', 301, current_setting('t.c2'), 803), 'ERR DKN01',
  'who manages the teachers only does not ask for a supplier''s link');
select is(pg_temp.ask(1, 'teacher', 401, current_setting('t.c1'), 804, true), 'ERR DKN01', 'an assistant asks for none');
select is(pg_temp.ask(1, 'pupil', 401, current_setting('t.c1'), 805), 'ERR DKU07', 'a link names a teacher or a supplier');
select set_config('t.l1', pg_temp.j(pg_temp.ask(4, 'teacher', 401, lower(current_setting('t.c1')), 806)) ->> 'link_id', false);
select is((select target_workspace_id from public.party_links where id = current_setting('t.l1')::uuid), pg_temp.u(102),
  'who manages the teachers asks with the code: the link names the code''s business');
select ok((select used_at is not null and party_link_id = current_setting('t.l1')::uuid from public.billing_party_link_codes
            where workspace_id = pg_temp.u(102)), 'the code is used, for that link');
select is(pg_temp.j(pg_temp.ask(4, 'teacher', 401, current_setting('t.c1'), 806)) ->> 'link_id', current_setting('t.l1'),
  'a replay by request id answers the same link');
select is(pg_temp.ask(4, 'teacher', 401, current_setting('t.c1'), 807), 'ERR DKU06', 'a used code opens nothing more');
select is((select count(*)::int from public.events where workspace_id = pg_temp.u(102) and type = 'party_link_requested'
             and payload ->> 'link' = current_setting('t.l1') and actor_member_id = pg_temp.u(202)), 1,
  'the business asked is told once, its owner the actor');
select set_config('t.l2', pg_temp.j(pg_temp.ask(1, 'supplier', 301, current_setting('t.c2'), 808)) ->> 'link_id', false);
select is((select subject_kind || ':' || supplier_id from public.party_links where id = current_setting('t.l2')::uuid),
  'supplier:' || pg_temp.u(301), 'the owner asks for the supplier''s link');

-- ── reading ──
select is(pg_temp.j(pg_temp.as_user(4, format('select public.party_links_v1(%L, %L)::text', pg_temp.u(101), 'teacher')))
            -> 0 ->> 'state', 'requested', 'the host reads its teacher''s link, asked');
select is(pg_temp.as_user(4, format('select public.party_links_v1(%L, %L)::text', pg_temp.u(101), 'supplier')), 'ERR DKN01',
  'and not the suppliers'' links without the purchases right');
select is((pg_temp.j(pg_temp.as_user(2, format('select public.party_links_asked_v1(%L)::text', pg_temp.u(102)))) -> 0)
            - 'link_id' - 'requested_at' - 'decided_at' - 'revoked_at',
  '{"host": "Studio Soleil", "subject_kind": "teacher", "subject": "Inès", "state": "requested"}'::jsonb,
  'the admin asked reads who asks for whom, nothing else of the host');
select is(pg_temp.as_user(3, format('select public.party_links_asked_v1(%L)::text', pg_temp.u(102))), 'ERR DKN01',
  'a plain member of the business asked reads none');
select is(pg_temp.as_user(4, 'select count(*)::text from public.party_links where subject_kind = ''teacher'''), '1',
  'who manages the teachers reads the teacher''s link row');
select is(pg_temp.as_user(4, 'select count(*)::text from public.party_links where subject_kind = ''supplier'''), '0',
  'and no supplier''s link row');
update public.workspaces set role_permissions = '{"member": ["managePurchases"]}' where id = pg_temp.u(101);
select is(pg_temp.as_user(4, 'select count(*)::text from public.party_links where subject_kind = ''supplier'''), '1',
  'who manages the purchases reads the supplier''s link row');
select is(pg_temp.as_user(4, 'select count(*)::text from public.party_links where subject_kind = ''teacher'''), '0',
  'and no teacher''s link row');
update public.workspaces set role_permissions = '{"member": ["manageServices"]}' where id = pg_temp.u(101);

-- ── deciding ──
select is(pg_temp.decide(3, current_setting('t.l1'), true), 'ERR DKU04', 'a plain member does not decide: the link is unknown to them');
select is(pg_temp.decide(1, current_setting('t.l1'), true), 'ERR DKU04', 'nor does the host');
select is(pg_temp.j(pg_temp.decide(2, current_setting('t.l1'), true)) ->> 'state', 'confirmed', 'the admin asked confirms');
select is((select payload ->> 'ended' from public.events where type = 'party_link_requested'
             and payload ->> 'link' = current_setting('t.l1')), 'confirmed', 'the notice ends with the decision');
select is(pg_temp.decide(2, current_setting('t.l1'), false), 'ERR DKD01', 'the other decision afterwards is refused');
select is(pg_temp.j(pg_temp.as_user(4, format('select public.party_links_v1(%L, %L)::text', pg_temp.u(101), 'teacher')))
            -> 0 ->> 'business', 'Inès Yoga', 'once confirmed, the host reads the business''s name');

-- ── revoking ──
select is(pg_temp.j(pg_temp.revoke_link(2, current_setting('t.l1'))) ->> 'state', 'revoked', 'the business asked revokes');
select is((select revoked_by from public.party_link_decisions where link_id = current_setting('t.l1')::uuid), pg_temp.u(202),
  'its member is recorded in its own table');
select is(pg_temp.j(pg_temp.revoke_link(1, current_setting('t.l2'))) ->> 'state', 'revoked', 'the host revokes the supplier''s link');

select * from finish();
rollback;
