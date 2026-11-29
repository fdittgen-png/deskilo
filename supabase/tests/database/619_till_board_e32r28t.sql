-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4474 (1016): a third till board, the LCDWiki E32R28T, names itself lcdwiki_e32r28t_v1. The owner is given a code for it
-- as for the two other boards, the code is kept for that board's profile, and a connected board of that profile may be
-- kept; a profile no board has is still refused, and the two other boards keep theirs. Rolled back.
begin;
select plan(6);

create or replace function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select format('00000000-0000-4000-8000-%s', lpad(n::text, 12, '0'))::uuid
$f$;
create or replace function pg_temp.run_as(p_user uuid, p_sql text) returns text language plpgsql as $f$
declare v text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', p_user, 'role', 'authenticated', 'aal', 'aal2')::text, true);
  set local role authenticated;
  begin
    execute p_sql into v;
  exception when others then
    v := 'ERR ' || sqlstate;
  end;
  reset role;
  perform set_config('request.jwt.claims', '', true);
  return v;
end
$f$;
create or replace function pg_temp.code_for(p_device int, p_profile text) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(1), format(
    'select public.till_terminal_code_create_v1(%L, %L, %L, %L, %L)::text',
    pg_temp.u(101), pg_temp.u(401), pg_temp.u(p_device), p_profile, lpad(to_hex(p_device), 64, '0')))
$f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values (pg_temp.u(1), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'tboard28-1@deskilo.test', '', now(), now(), now());
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, vat_regime, feature_flags) values
  (pg_temp.u(101), 'Till boards 2.8', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), 'vat_registered',
   '{"services": true, "invoicing": true, "standaloneInvoicing": true, "counterReceipts": true, "counterTillSessions": true, "counterEmbeddedTerminal": true}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active');
insert into public.counter_tills (id, workspace_id, name, active) values (pg_temp.u(401), pg_temp.u(101), 'Front counter', true);

select set_config('t.c28', pg_temp.code_for(511, 'lcdwiki_e32r28t_v1'), false);
select ok(current_setting('t.c28') like '{%' and current_setting('t.c28')::jsonb ->> 'code' ~ '^[0-9A-HJKMNP-TV-Z]{4}-[0-9A-HJKMNP-TV-Z]{4}-[0-9A-HJKMNP-TV-Z]{4}$',
  'the owner is given a code for an E32R28T board: ' || current_setting('t.c28'));
select is((select board_profile from public.till_terminal_codes where device_id = pg_temp.u(511)), 'lcdwiki_e32r28t_v1',
  'the code is kept for that board''s profile');
select ok(pg_get_constraintdef((select oid from pg_constraint where conname = 'till_terminals_board_profile_check')) ~ 'lcdwiki_e32r28t_v1',
  'a connected board of that profile may be kept');
select is(pg_temp.code_for(512, 'some_other_board'), 'ERR DKL02', 'a profile no board has is still refused');
select ok(pg_temp.code_for(513, 'lcdwiki_e32r40t_v1') like '{%', 'the E32R40T keeps its code');
select ok(pg_temp.code_for(514, 'ideaspark_st7789_v1') like '{%', 'and the ideaspark its own');

select * from finish();
rollback;
