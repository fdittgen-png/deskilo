-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4366 (1054): what a till offers of the receipt once a sale is made -- printed, shared or nothing by itself -- is set
-- per till by who manages the sites, read by the cashier, cleared back to the device's printer setting with null; a
-- cashier who does not manage the sites, an unknown offer and a till of another business are refused. Rolled back.
begin;
select plan(9);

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

create or replace function pg_temp.offer(p_user int, p_till int, p_offer text) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.counter_till_receipt_offer_set_v1(%L, %L, %L)::text',
    pg_temp.u(101), pg_temp.u(p_till), p_offer))
$f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'toffer-' || n || '@deskilo.test', '', now(), now(), now()
  from generate_series(1, 2) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, vat_regime, feature_flags, role_permissions) values
  (pg_temp.u(101), 'Offer shop', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), 'vat_registered',
   '{"services": true, "invoicing": true, "standaloneInvoicing": true, "counterReceipts": true, "counterTillSessions": true}',
   '{"member": ["issueInvoices"]}'),
  (pg_temp.u(102), 'Other shop', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), 'vat_registered',
   '{"services": true, "invoicing": true, "standaloneInvoicing": true, "counterReceipts": true, "counterTillSessions": true}', '{}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active');
insert into public.counter_tills (id, workspace_id, name, active) values
  (pg_temp.u(401), pg_temp.u(101), 'Front', true),
  (pg_temp.u(403), pg_temp.u(102), 'Elsewhere', true);

select is((select receipt_offer from public.counter_tills where id = pg_temp.u(401)), null, 'a till follows its device''s printer setting');
select is(pg_temp.offer(1, 401, 'share')::jsonb ->> 'receipt_offer', 'share', 'the owner sets the front till to share the receipt');
select is(pg_temp.run_as(pg_temp.u(2), format('select receipt_offer from public.counter_tills where id = %L', pg_temp.u(401))), 'share',
  'a cashier reads what the till offers');
select is(pg_temp.offer(1, 401, 'none')::jsonb ->> 'receipt_offer', 'none', 'nothing by itself');
select is(pg_temp.offer(1, 401, null)::jsonb -> 'receipt_offer', 'null'::jsonb, 'null gives it back to the device');
select is(pg_temp.offer(2, 401, 'print'), 'ERR DKN01', 'a cashier who does not manage the sites sets nothing');
select is(pg_temp.offer(1, 401, 'email'), 'ERR DKL02 {"value": "email", "reason": "receipt_offer"}', 'an unknown offer is refused');
select is(pg_temp.offer(1, 403, 'print'), 'ERR DKL02 {"reason": "till"}', 'a till of another business is refused');
select is((select receipt_offer from public.counter_tills where id = pg_temp.u(401)), null, 'the refusals changed nothing');

select * from finish();
rollback;
