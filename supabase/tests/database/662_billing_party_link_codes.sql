-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4565 (1059): a business gives a supplier a link code instead of its business id. An admin makes a code (shown once,
-- stored as its hash, ten characters of base-32 in two groups); a replay answers the same code without it. A plain member
-- and an assistant make none. The seller asks with the code, typed in any case, with spaces or dashes; the link names the
-- code's business, the code is used, and 1049's notice is raised. An unknown, used, expired, revoked or own code is refused
-- as an unknown business id (DKU06). A replay by request id answers the same link; with another code it is refused. A live
-- link is the answer and leaves the code unused. Only an admin of the business revokes; only its members who manage
-- members read the codes. The codes are exported. Rolled back.
begin;
select plan(29);

create or replace function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select format('00000000-0000-4000-8000-%s', lpad(n::text, 12, '0'))::uuid
$f$;
create or replace function pg_temp.as_user(n int, p_sql text, p_client boolean default false) returns text language plpgsql as $f$
declare v text;
begin
  perform set_config('request.jwt.claims', (jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')
    || case when p_client then '{"client_id": "assistant-4565"}'::jsonb else '{}'::jsonb end)::text, true);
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
create or replace function pg_temp.make(n int, p_ws int, p_req int, p_client boolean default false) returns text language sql as $f$
  select pg_temp.as_user(n, format('select public.make_billing_party_link_code_v1(%L, %L)::text', pg_temp.u(p_ws), pg_temp.u(p_req)), p_client)
$f$;
create or replace function pg_temp.ask_code(n int, p_member int, p_code text, p_req int) returns text language sql as $f$
  select pg_temp.as_user(n, format('select public.request_billing_party_link_by_code_v1(%L, %L, %L, %L)::text',
    pg_temp.u(101), pg_temp.u(p_member), p_code, pg_temp.u(p_req)))
$f$;
create or replace function pg_temp.revoke_code(n int, p_code text) returns text language sql as $f$
  select pg_temp.as_user(n, format('select public.revoke_billing_party_link_code_v1(%L)::text', p_code))
$f$;
grant execute on all functions in schema pg_temp to authenticated;

-- the seller (101: owner 1, a coworker 4), the business asked (102: owner 2, a plain member 3), another business (103)
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'link4565-' || n || '@deskilo.test', '',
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

-- ── making a code ──
select set_config('t.c', pg_temp.make(2, 102, 911), false);
select ok(pg_temp.j(current_setting('t.c')) ->> 'code' ~ '^[0-9A-HJKMNP-TV-Z]{5}-[0-9A-HJKMNP-TV-Z]{5}$',
  'an admin of the business makes a code: ten characters of base-32 in two groups');
select ok((pg_temp.j(current_setting('t.c')) ->> 'expires_at')::timestamptz between now() + interval '13 days' and now() + interval '15 days',
  'it lives two weeks');
select is(pg_temp.j(pg_temp.make(2, 102, 911)) ->> 'code_id', pg_temp.j(current_setting('t.c')) ->> 'code_id',
  'the same request again answers the same code');
select is(pg_temp.j(pg_temp.make(2, 102, 911)) ->> 'code', null, 'without the code: it was shown once');
select is((select count(*)::int from public.billing_party_link_codes
            where code_hash = public.billing_party_link_code_hash(pg_temp.j(current_setting('t.c')) ->> 'code')
              and code_hash <> pg_temp.j(current_setting('t.c')) ->> 'code'), 1,
  'the code is stored as its hash, never as itself');
select is(pg_temp.make(3, 102, 912), 'ERR DKN01', 'a plain member of the business makes no code');
select is(pg_temp.make(2, 102, 913, true), 'ERR DKN01', 'an assistant acting for the admin makes none');
select is(pg_temp.make(1, 102, 914), 'ERR DKN01', 'nor does an admin of another business');
select ok(public.billing_party_link_code_hash('ab1-0x0yz zv') = public.billing_party_link_code_hash('ABL0XOYZZV')
          and public.billing_party_link_code_hash(' i0-o ') = public.billing_party_link_code_hash('100'),
  'a code is read without spaces or dashes, in either case, I and L as 1 and O as 0');

-- ── asking with it ──
select is(pg_temp.ask_code(1, 301, 'NOT-A-CODE', 921), 'ERR DKU06', 'an unknown code is refused as an unknown business');
select set_config('t.a', pg_temp.ask_code(1, 301, lower(replace(pg_temp.j(current_setting('t.c')) ->> 'code', '-', ' ')), 922), false);
select is(pg_temp.j(current_setting('t.a')) ->> 'state', 'requested', 'the seller asks with the code, typed in lower case with a space');
select is(pg_temp.j(current_setting('t.a')) ->> 'target_workspace_id', pg_temp.u(102)::text, 'the link names the business that gave the code');
select is((select (link_id::text = pg_temp.j(current_setting('t.a')) ->> 'link_id') and used_at is not null
             from public.billing_party_link_codes where id = (pg_temp.j(current_setting('t.c')) ->> 'code_id')::uuid), true,
  'the code is used, for that link');
select is((select count(*)::int from public.events where workspace_id = pg_temp.u(102) and type = 'billing_party_link_requested'), 1,
  'the business asked is told, as for a request by id');
select is(pg_temp.j(pg_temp.ask_code(1, 301, pg_temp.j(current_setting('t.c')) ->> 'code', 922)) ->> 'replayed', 'true',
  'the same request again answers the same link');
select is(pg_temp.ask_code(1, 301, 'ZZZZZ-ZZZZZ', 922), 'ERR DKU07', 'the same request id with another code is refused');
select is(pg_temp.ask_code(1, 302, pg_temp.j(current_setting('t.c')) ->> 'code', 923), 'ERR DKU06', 'a used code is refused');
select is(pg_temp.ask_code(4, 302, pg_temp.j(pg_temp.make(2, 102, 915)) ->> 'code', 924), 'ERR DKN01',
  'a coworker who does not manage the billing customers cannot ask');

-- ── a live link is the answer ──
select set_config('t.d', pg_temp.make(2, 102, 916), false);
select is(pg_temp.j(pg_temp.ask_code(1, 301, pg_temp.j(current_setting('t.d')) ->> 'code', 925)) ->> 'link_id',
  pg_temp.j(current_setting('t.a')) ->> 'link_id', 'a customer already asked for answers its live link');
select is((select used_at from public.billing_party_link_codes where id = (pg_temp.j(current_setting('t.d')) ->> 'code_id')::uuid), null,
  'and the code stays unused');

-- ── refused codes ──
select set_config('t.e', pg_temp.make(2, 102, 917), false);
update public.billing_party_link_codes set expires_at = now() - interval '1 second'
 where id = (pg_temp.j(current_setting('t.e')) ->> 'code_id')::uuid;
select is(pg_temp.ask_code(1, 302, pg_temp.j(current_setting('t.e')) ->> 'code', 926), 'ERR DKU06', 'an expired code is refused');
select is(pg_temp.ask_code(1, 302, pg_temp.j(pg_temp.make(1, 101, 918)) ->> 'code', 927), 'ERR DKU06',
  'a code of the seller''s own business is refused');
select is(pg_temp.revoke_code(3, pg_temp.j(current_setting('t.d')) ->> 'code_id'), 'ERR DKU04', 'a plain member revokes no code');
select is(pg_temp.revoke_code(1, pg_temp.j(current_setting('t.d')) ->> 'code_id'), 'ERR DKU04', 'nor another business');
select ok(pg_temp.j(pg_temp.revoke_code(2, pg_temp.j(current_setting('t.d')) ->> 'code_id')) ->> 'revoked_at' is not null
          and pg_temp.j(pg_temp.revoke_code(2, pg_temp.j(current_setting('t.d')) ->> 'code_id')) ->> 'replayed' = 'true',
  'an admin of the business revokes its code; revoked again, it is the same answer');
select is(pg_temp.ask_code(1, 302, pg_temp.j(current_setting('t.d')) ->> 'code', 928), 'ERR DKU06', 'a revoked code is refused');

-- ── who reads the codes ──
select is(pg_temp.as_user(3, 'select count(*)::text from public.billing_party_link_codes')
          || ' ' || pg_temp.as_user(1, format('select count(*)::text from public.billing_party_link_codes where workspace_id = %L', pg_temp.u(102))),
  '0 0', 'a plain member of the business and the seller read no code of it');
select is(pg_temp.as_user(2, format('select count(*)::text from public.billing_party_link_codes where workspace_id = %L', pg_temp.u(102))), '4',
  'its admin reads the four codes it made');
select ok(exists (select 1 from public.export_tables where table_name = 'billing_party_link_codes'),
  'the codes are exported with the business that made them');

select * from finish();
rollback;
