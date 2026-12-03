-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4368 (1063): what opens a till's cash drawer -- nothing, its receipt printer or its board -- is one choice per till, set
-- by who manages the sites, read by the cashier, cleared back to the device's printer setting with null; a cashier who
-- does not manage the sites, an unknown transport, one whose feature is off and a till of another business are refused.
-- Rolled back.
begin;
select plan(11);

create or replace function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select format('00000000-0000-4000-8000-%s', lpad(n::text, 12, '0'))::uuid
$f$;

create or replace function pg_temp.run_as(p_user uuid, p_sql text) returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', p_user, 'role', 'authenticated', 'aal', 'aal2')::text, true);
  set local role authenticated;
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics d = pg_exception_detail;
    v := 'ERR ' || sqlstate || coalesce(' ' || nullif(d, ''), '');
  end;
  reset role;
  perform set_config('request.jwt.claims', '', true);
  return v;
end
$f$;

create or replace function pg_temp.drawer(p_user int, p_till int, p_transport text) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.counter_till_drawer_transport_set_v1(%L, %L, %L)::text',
    pg_temp.u(101), pg_temp.u(p_till), p_transport))
$f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'tdrawer-' || n || '@deskilo.test', '', now(), now(), now()
  from generate_series(1, 2) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, vat_regime, feature_flags, role_permissions) values
  (pg_temp.u(101), 'Drawer shop', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), 'vat_registered',
   '{"services": true, "invoicing": true, "standaloneInvoicing": true, "counterReceipts": true, "counterTillSessions": true, "counterReceiptPrinter": true}',
   '{"member": ["issueInvoices"]}'),
  (pg_temp.u(102), 'Other shop', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), 'vat_registered',
   '{"services": true, "invoicing": true, "standaloneInvoicing": true, "counterReceipts": true, "counterTillSessions": true}', '{}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active');
insert into public.counter_tills (id, workspace_id, name, active) values
  (pg_temp.u(401), pg_temp.u(101), 'Front', true),
  (pg_temp.u(403), pg_temp.u(102), 'Elsewhere', true);

select is((select drawer_transport from public.counter_tills where id = pg_temp.u(401)), null, 'a till leaves its drawer to its device''s printer setting');
select is(pg_temp.drawer(1, 401, 'printer')::jsonb ->> 'drawer_transport', 'printer', 'the owner names the receipt printer');
select is(pg_temp.run_as(pg_temp.u(2), format('select drawer_transport from public.counter_tills where id = %L', pg_temp.u(401))), 'printer',
  'a cashier reads what opens the drawer');
select is(pg_temp.drawer(1, 401, 'terminal'), 'ERR DKL02 {"value": "terminal", "reason": "drawer_transport_off"}',
  'the board is refused while the business does not use till boards');
select is(pg_temp.drawer(2, 401, 'none'), 'ERR DKN01', 'a cashier who does not manage the sites sets nothing');
select is(pg_temp.drawer(1, 401, 'gpio'), 'ERR DKL02 {"value": "gpio", "reason": "drawer_transport"}', 'an unknown transport is refused');
select is(pg_temp.drawer(1, 403, 'none'), 'ERR DKL02 {"reason": "till"}', 'a till of another business is refused');
select is((select drawer_transport from public.counter_tills where id = pg_temp.u(401)), 'printer', 'the refusals changed nothing');
update public.workspaces set feature_flags = feature_flags || '{"counterEmbeddedTerminal": true}' where id = pg_temp.u(101);
select is(pg_temp.drawer(1, 401, 'terminal')::jsonb ->> 'drawer_transport', 'terminal', 'with till boards on, the board is named, and no printer is');
select is(pg_temp.drawer(1, 401, 'none')::jsonb ->> 'drawer_transport', 'none', 'nothing opens it by itself');
select is(pg_temp.drawer(1, 401, null)::jsonb -> 'drawer_transport', 'null'::jsonb, 'null gives it back to the device');

select * from finish();
rollback;
