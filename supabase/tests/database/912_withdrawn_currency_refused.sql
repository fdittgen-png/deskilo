-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #5287 (1218) -- a new workspace is not created in a currency already withdrawn on its own day.
-- A current currency (EUR) creates a workspace. Bulgaria's lev (BGN, withdrawn 2026-01-01) is refused with DKR04 by
-- create_workspace and by create_workspace_once, and the refused creation leaves nothing: no workspace, no twin, no
-- request claim. The day is the workspace's own: a test currency withdrawn on today's date at UTC+14 is refused for a
-- workspace in that zone and still accepted, the day before its withdrawal, for one at UTC-11 (always a day or two
-- behind). An existing workspace in a withdrawn currency keeps it, and its other settings still save. Rolled back.
begin;
select plan(11);

create function pg_temp.u(n int) returns uuid language sql as $$
  select ('00000000-0000-4000-8000-00005287' || lpad(n::text, 4, '0'))::uuid;
$$;
create function pg_temp.act_as(p_user uuid) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims', jsonb_build_object(
    'sub', p_user, 'role', 'authenticated', 'aal', 'aal2')::text, true);
  execute 'set local role authenticated';
end;
$$;
create function pg_temp.refusal_detail() returns text language plpgsql as $$
declare
  v_detail text;
begin
  perform public.create_workspace('Lev Detail 5287', 'BG', 'BGN', 'Europe/Sofia', 'dev', false, null);
  return 'created';
exception when sqlstate 'DKR04' then
  get stacked diagnostics v_detail = pg_exception_detail;
  return v_detail;
end;
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at) values
 (pg_temp.u(1), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'owner-5287@deskilo.test', '', now(), now(), now());

-- A test currency withdrawn on today's date in Kiritimati (UTC+14): Pago Pago (UTC-11) is still on the day before.
do $setup$
begin
  insert into public.currency_reference (code, minor_digits, business, withdrawn_on)
  values ('XQZ', 2, true, (now() at time zone 'Pacific/Kiritimati')::date);
  -- An existing business in BGN, from before the rule.
  insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by)
  values (pg_temp.u(900), 'Lev Before 5287', 'BG', 'BGN', 'Europe/Sofia', pg_temp.u(1));
end;
$setup$;

-- ── success: a current currency ──────────────────────────────────────────
select pg_temp.act_as(pg_temp.u(1));
select isnt(public.create_workspace('Euro 5287', 'BG', 'EUR', 'Europe/Sofia', 'dev', true, null), null,
  'a workspace in a current currency (EUR) is created');

-- ── refusal: a withdrawn currency, after its day ─────────────────────────
select throws_ok($$select public.create_workspace('Lev 5287', 'BG', 'BGN', 'Europe/Sofia', 'dev', true, null)$$,
  'DKR04', null, 'a workspace in BGN, withdrawn on 2026-01-01, is refused with DKR04');
select throws_ok($$select public.create_workspace('Lev 5287', 'BG', 'bgn', 'Europe/Sofia', 'prod', false, null)$$,
  'DKR04', null, 'the code is read whatever its case, without a twin too');
select throws_ok($$select public.create_workspace_once(gen_random_uuid(), 'Lev Once 5287', 'BG', 'BGN', 'Europe/Sofia', 'dev', true, null, null)$$,
  'DKR04', null, 'create_workspace_once is refused the same way');
reset role;
select is((select count(*)::int from public.workspaces where name in ('Lev 5287', 'Lev Once 5287')), 0,
  'a refused creation leaves no workspace and no twin');
select is((select count(*)::int from public.workspace_creation_requests where created_by = pg_temp.u(1) and created_workspace_id is null), 0,
  'a refused create_workspace_once leaves no request claim behind');

-- The detail names the currency and the day it was withdrawn.
select pg_temp.act_as(pg_temp.u(1));
select is(pg_temp.refusal_detail()::jsonb, '{"currency": "BGN", "withdrawn_on": "2026-01-01"}'::jsonb,
  'the refusal names the currency and its withdrawal day');

-- ── the edge: the workspace's own day, the day before the withdrawal ─────
select isnt(public.create_workspace('Edge Before 5287', 'BG', 'XQZ', 'Pacific/Pago_Pago', 'dev', false, null), null,
  'on the day before the withdrawal, in the workspace''s own zone, the currency is still accepted');
select throws_ok($$select public.create_workspace('Edge On 5287', 'BG', 'XQZ', 'Pacific/Kiritimati', 'dev', false, null)$$,
  'DKR04', null, 'on the day of the withdrawal, in the workspace''s own zone, it is refused');

-- ── an existing workspace keeps its currency, and its settings still save ──
reset role;
update public.workspaces set name = 'Lev Before 5287 renamed' where id = pg_temp.u(900);
select is((select currency_code from public.workspaces where id = pg_temp.u(900)), 'BGN',
  'an existing workspace in BGN keeps the currency it stores');
select is((select name from public.workspaces where id = pg_temp.u(900)), 'Lev Before 5287 renamed',
  'and another of its settings still saves');

select * from finish();
rollback;
