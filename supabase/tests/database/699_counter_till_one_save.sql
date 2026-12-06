-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4631 (1098): a till is saved in one command, its notes and coins, its receipt and its drawer with it. A new till takes
-- them in the same save; a replay answers the first save; a setting left out stays, one set to null goes back to the
-- device; a refused part names itself and leaves the whole till as it was, its name included; who does not manage the
-- sites, another business's site, an unknown setting and a business without till sessions are refused. Rolled back.
begin;
select plan(15);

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
-- a save as [p_user] makes it in [p_ws]: the till (null: a new one), its name, its site and its settings
create or replace function pg_temp.save(p_user int, p_ws int, p_req int, p_till uuid, p_name text, p_site int, p_settings text)
returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.counter_till_save_v3(%L, %L, %L, %L, %L, true, null, %L::jsonb)::text',
    pg_temp.u(p_ws), pg_temp.u(p_req), p_till, p_name, case when p_site > 0 then pg_temp.u(p_site) end, p_settings))
$f$;
create or replace function pg_temp.till(p_name text) returns text language sql stable as $f$
  select concat_ws(' | ', t.name, t.site_id = pg_temp.u(501), coalesce(array_to_string(t.denominations, ','), 'all'),
                   coalesce(t.receipt_offer, 'device'), coalesce(t.drawer_transport, 'device'))
    from public.counter_tills t where t.workspace_id = pg_temp.u(101) and t.name = p_name
$f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'tsave-' || n || '@deskilo.test', '', now(), now(), now()
  from generate_series(1, 2) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, vat_regime, feature_flags, role_permissions) values
  (pg_temp.u(101), 'Till shop', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), 'vat_registered',
   '{"services": true, "invoicing": true, "standaloneInvoicing": true, "counterReceipts": true, "counterTillSessions": true, "counterReceiptPrinter": true}',
   '{"member": ["issueInvoices"]}'),
  (pg_temp.u(102), 'No sessions', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), 'vat_registered',
   '{"services": true, "invoicing": true, "standaloneInvoicing": true, "counterReceipts": true}', '{}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active'),
  (pg_temp.u(203), pg_temp.u(102), pg_temp.u(1), true, true, 'active');
insert into public.sites (id, workspace_id, name) values
  (pg_temp.u(501), pg_temp.u(101), 'Market hall'),
  (pg_temp.u(502), pg_temp.u(102), 'Elsewhere');

-- a new till, whole
select is(pg_temp.save(1, 101, 901, null, 'Front', 501, '{"denominations": [5000, 2000], "receipt_offer": "print", "drawer_transport": "printer"}')::jsonb
            - 'till_id' - 'site_id' - 'selling_place_id',
  '{"name": "Front", "active": true, "replayed": false, "denominations": [5000, 2000], "receipt_offer": "print", "drawer_transport": "printer"}'::jsonb,
  'a new till is saved with its site, its notes and coins, its receipt and its drawer in one command');
select is(pg_temp.till('Front'), 'Front | t | 5000,2000 | print | printer', 'and holds them all');
select is(pg_temp.save(1, 101, 901, null, 'Front', 501, '{"denominations": [5000, 2000], "receipt_offer": "print", "drawer_transport": "printer"}')::jsonb ->> 'replayed',
  'true', 'the same request answers the first save');
select is((select count(*)::int from public.counter_tills where workspace_id = pg_temp.u(101)), 1, 'and makes no second till');
select set_config('t.front', (select id::text from public.counter_tills where workspace_id = pg_temp.u(101) and name = 'Front'), false);

-- an edit
select is(pg_temp.save(1, 101, 902, current_setting('t.front')::uuid, 'Front', 501, '{"receipt_offer": "share", "denominations": []}')::jsonb ->> 'receipt_offer',
  'share', 'an edit changes what it names');
select is(pg_temp.till('Front'), 'Front | t | all | share | printer', 'an empty list carries every note and coin; the drawer left out stays');
select is(pg_temp.save(1, 101, 903, current_setting('t.front')::uuid, 'Front', 501, '{"drawer_transport": null}')::jsonb ->> 'drawer_transport',
  null, 'a setting set to null goes back to the device');

-- a refused part leaves the whole till as it was
select is(pg_temp.save(1, 101, 904, current_setting('t.front')::uuid, 'Counter', 501, '{"denominations": [5000, 3]}'),
  'ERR DKL02 {"value": 3, "reason": "denomination"}', 'a value the currency has no note or coin of is named');
select is(pg_temp.save(1, 101, 905, current_setting('t.front')::uuid, 'Counter', 501, '{"drawer_transport": "terminal"}'),
  'ERR DKL02 {"value": "terminal", "reason": "drawer_transport_off"}', 'a drawer the business does not use is named');
select is(pg_temp.save(1, 101, 906, current_setting('t.front')::uuid, 'Counter', 501, '{"receipt_offer": "fax"}'),
  'ERR DKL02 {"value": "fax", "reason": "receipt_offer"}', 'an unknown receipt is named');
select is(pg_temp.till('Front'), 'Front | t | all | share | device', 'after each refusal the till keeps its name and its settings');

select is(pg_temp.save(1, 101, 907, null, 'Kiosk', 0, '{"colour": "red"}'), 'ERR DKL02 {"reason": "settings"}', 'an unknown setting is refused');
select is(pg_temp.save(2, 101, 908, null, 'Kiosk', 0, '{}'), 'ERR DKN01', 'who does not manage the sites saves no till');
select is(pg_temp.save(1, 101, 909, null, 'Kiosk', 502, '{}'), 'ERR DKL12 {"reason": "site_unknown"}', 'another business''s site is refused');
select is(pg_temp.save(1, 102, 910, null, 'Kiosk', 0, '{"receipt_offer": "print"}'), 'ERR DKG01',
  'without till sessions no till is saved, settings or not');

select * from finish();
rollback;
