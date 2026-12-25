-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Bringing a file is a function of the business (1382): on where nobody decided, off it refuses the four calls of whoever
-- has the right, before it looks at the kind or the file, and what was brought before is still read by that person; on
-- again, the same file goes on. Whoever has no right, a stranger and a signed-out caller hear of the right alone and
-- never of what is off. Rolled back.
begin;
select plan(24);

create function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select format('00000000-0000-4000-8000-1382%s', lpad(n::text, 8, '0'))::uuid $f$;
-- What a person gets for a statement: its answer, or the code and the words of the refusal. Null is signed out.
create function pg_temp.run_as(p_user int, p_sql text) returns text language plpgsql as $f$
declare v text;
begin
  if p_user is not null then
    perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(p_user), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  end if;
  set local role authenticated;
  begin
    execute p_sql into v;
  exception when others then
    v := sqlstate || ' ' || sqlerrm;
  end;
  reset role;
  perform set_config('request.jwt.claims', '', true);
  return v;
end $f$;
create function pg_temp.stage(p_user int, p_req int, p_kind text, p_hash text) returns text language sql as $f$
  select pg_temp.run_as(p_user, format('select public.take_on_stage_v1(%L, %L, %L, ''file.csv'', %L, %L::jsonb) ->> ''state''',
    pg_temp.u(101), pg_temp.u(p_req), p_kind, repeat(p_hash, 64), '[{"key": "1001", "name": "Paper Mill", "country_code": "FR"}]')) $f$;
create function pg_temp.batch() returns uuid language sql stable as $f$
  select id from public.take_on_batches where workspace_id = pg_temp.u(101) $f$;
-- One of the three calls about the file that was brought: check, apply or undo.
create function pg_temp.asks(p_user int, p_call text, p_batch uuid default pg_temp.batch()) returns text language sql as $f$
  select pg_temp.run_as(p_user, format('select public.take_on_%s_v1(%L, %L) ->> ''state''', p_call, pg_temp.u(101), p_batch)) $f$;
-- What a person reads of the files and of their lines.
create function pg_temp.reads(p_user int) returns text language sql as $f$
  select pg_temp.run_as(p_user, 'select (select count(*) from public.take_on_batches) || '' '' || (select count(*) from public.take_on_rows)') $f$;
create function pg_temp.switch(p_flags jsonb) returns void language sql as $f$
  update public.workspaces set feature_flags = '{"purchases": true, "supplyExpenses": true, "customRoles": true}'::jsonb || p_flags
   where id = pg_temp.u(101) $f$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'takeonfeature' || n || '@deskilo.test', '', now(), now(), now()
  from generate_series(1, 3) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, environment, feature_flags)
values (pg_temp.u(101), 'Shop', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), 'dev', '{"purchases": true, "supplyExpenses": true, "customRoles": true}');
-- 1 owns the business; 2 belongs to it without a right; 3 belongs to none
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, managed_name, subscription_pct, overage_policy, origin) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '', 0, 'blocked', 'founder'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active', '', 0, 'blocked', 'invited');

-- ── on by default ──
select ok(public.feature_effective(pg_temp.u(101), 'dataTakeOn'), 'a business that never decided brings files');
select is(pg_temp.stage(1, 1, 'suppliers', 'a'), 'staged', 'its owner hands a file over');
select is(pg_temp.asks(1, 'check'), 'staged', 'and checks it');
select is(pg_temp.reads(1), '1 1', 'and reads it');
select is(pg_temp.stage(2, 2, 'suppliers', 'b'), 'DKN01 not allowed to manage suppliers', 'somebody without the right hears of the right');

-- ── off by hand ──
do $$ begin perform pg_temp.switch('{"dataTakeOn": false}'); end $$;
select is(pg_temp.stage(1, 3, 'suppliers', 'c'), 'DKN01 bringing files is switched off here', 'off: no file is handed over');
select is(pg_temp.asks(1, 'check'), 'DKN01 bringing files is switched off here', 'off: none is checked');
select is(pg_temp.asks(1, 'apply'), 'DKN01 bringing files is switched off here', 'off: none is added');
select is(pg_temp.asks(1, 'undo'), 'DKN01 bringing files is switched off here', 'off: none is taken back');
select is(pg_temp.stage(1, 5, 'invoices', 'c'), 'DKN01 bringing files is switched off here', 'off is said before a kind nobody knows');
select is(pg_temp.asks(1, 'check', pg_temp.u(999)), 'DKN01 bringing files is switched off here', 'and before a file nobody knows');
select is(pg_temp.stage(2, 4, 'suppliers', 'c'), 'DKN01 not allowed to manage suppliers', 'somebody without the right does not hear what is off');
select is(pg_temp.stage(3, 7, 'suppliers', 'c') like '%switched off%', false, 'nor does a stranger');
select is(pg_temp.stage(null, 6, 'suppliers', 'c') like 'DKN01 %signed in', true, 'signed out, one is told to sign in and not what is off');
select is(pg_temp.reads(1), '1 1', 'what was brought before is still read by whoever has the right');
select is(pg_temp.reads(2), '0 0', 'and by nobody else');
select is(pg_temp.reads(3), '0 0', 'a stranger reads nothing');
select is((select count(*) from public.suppliers where workspace_id = pg_temp.u(101)), 0::bigint, 'nothing was written while it was off');

-- ── on by hand ──
do $$ begin perform pg_temp.switch('{"dataTakeOn": true}'); end $$;
select is(pg_temp.asks(1, 'apply'), 'applied', 'on again: the same file goes on');
select is((select count(*) from public.suppliers where workspace_id = pg_temp.u(101)), 1::bigint, 'and its supplier is there');
select is(pg_temp.asks(1, 'undo'), 'undone', 'and it is taken back');

-- ── the doors and the setting ──
select is((select string_agg(p.proname, ' ' order by p.proname collate "C") from pg_proc p join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'public' and p.proname in ('take_on_function_guard', 'take_on_right_guard', 'take_on_guard', 'take_on_any_guard')
    and (has_function_privilege('authenticated', p.oid, 'execute') or has_function_privilege('anon', p.oid, 'execute'))), null, 'nobody calls a guard from outside');
select is((select default_value #>> '{}' || ' ' || min_value || ' ' || max_value || ' ' || unit || ' ' || group_key || ' ' || edit_permission
  from public.setting_definitions where key = 'take_on.max_bytes'), '10000000 100000 50000000 bytes business workspaceSettings', 'how large a file may be has its limits');
select is((select string_agg(d.edit_permission || ' ' || d.group_key || ' ' || d.scopes::text, ' ') from (select distinct edit_permission, group_key, scopes
  from public.setting_definitions where key in ('take_on.max_bytes', 'take_on.max_rows')) d), 'workspaceSettings business {workspace}', 'and is changed by whoever changes how many lines it may have');

select * from finish();
rollback;
