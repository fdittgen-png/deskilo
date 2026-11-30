-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4532 (1027): an accounting export starts from the profile its issuer keeps. The owner keeps a DATEV profile per issuer site with the
-- right and the feature, a plain member cannot; the numbers are validated (consultant 1-7 digits, client 1-5, account length 4-8); one
-- active profile per issuer, target and format; an issuer's site must be the business's; a profile is never deleted and never changes
-- its issuer or format; an export is logged with the profile it started from, and one that names another business's profile is refused
-- (DKX05); two issuers keep their own settings. Rolled back.
begin;
select plan(19);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00004532' || lpad(n::text, 4, '0'))::uuid;
$$;
create function pg_temp.run_as(n int, p_sql text) returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  execute 'set local role authenticated';
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics d = pg_exception_detail;
    v := 'ERR ' || sqlstate || coalesce(' ' || nullif(d, ''), '');
  end;
  execute 'reset role';
  return coalesce(v, 'null');
end $f$;
create function pg_temp.try(p_sql text) returns text language plpgsql as $f$
declare v text; d text;
begin
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics d = pg_exception_detail;
    v := 'ERR ' || sqlstate || coalesce(' ' || nullif(d, ''), '');
  end;
  return coalesce(v, 'null');
end $f$;
create function pg_temp.save(p_user int, p_ws int, p_body jsonb) returns text language sql as $f$
  select pg_temp.run_as(p_user, format('select public.accounting_export_profile_save_v1(%L, gen_random_uuid(), %L::jsonb)::text', pg_temp.u(p_ws), p_body))
$f$;
create function pg_temp.log(p_user int, p_ws int, p_profile text) returns text language sql as $f$
  select pg_temp.run_as(p_user, format('select public.record_book_export_v1(%L, ''datev'', ''2026-01-01'', ''2026-12-31'', %L, 10, 5, 0, ''{}''::jsonb, %L)::text',
    pg_temp.u(p_ws), repeat('a', 64), p_profile))
$f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'expprof' || n || '@example.test', '', now(), now(), now()
  from generate_series(1, 3) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags) values
  (pg_temp.u(101), 'Profiles 4532', 'DE', 'EUR', 'Europe/Berlin', pg_temp.u(1), '{"accountingBook": true, "accountingConnectors": true, "accountingExportProfiles": true}'),
  (pg_temp.u(102), 'Other 4532', 'DE', 'EUR', 'Europe/Berlin', pg_temp.u(1), '{"accountingBook": true, "accountingConnectors": true, "accountingExportProfiles": true}'),
  (pg_temp.u(103), 'Off 4532', 'DE', 'EUR', 'Europe/Berlin', pg_temp.u(1), '{"accountingBook": true, "accountingConnectors": true, "accountingExportProfiles": false}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active', '2026-01-01'),
  (pg_temp.u(203), pg_temp.u(102), pg_temp.u(1), true, true, 'active', '2026-01-01'),
  (pg_temp.u(204), pg_temp.u(103), pg_temp.u(1), true, true, 'active', '2026-01-01');
insert into public.sites (id, workspace_id, name) values
  (pg_temp.u(301), pg_temp.u(101), 'Berlin'), (pg_temp.u(302), pg_temp.u(101), 'Hamburg'), (pg_temp.u(303), pg_temp.u(102), 'Munich');

-- ── the owner keeps the profiles ──
select set_config('p.a', pg_temp.save(1, 101, format('{"issuer_site_id": "%s", "target": "datev", "format_id": "datev", "settings": {"consultant_number": "1234567", "client_number": "12345", "account_length": 4, "debtor_base": 10000, "creditor_base": 70000, "cost_centre": "BER", "voucher_links": true}}', pg_temp.u(301))::jsonb), false);
select ok(current_setting('p.a') like '{%', 'the owner keeps a DATEV profile for an issuer: ' || current_setting('p.a'));
select is(current_setting('p.a')::jsonb #>> '{settings,consultant_number}', '1234567', 'with the numbers it was given');
select is(pg_temp.save(2, 101, '{"target": "datev", "format_id": "datev", "settings": {}}'), 'ERR DKN01', 'a plain member cannot');
select is(pg_temp.save(1, 103, '{"target": "datev", "format_id": "datev", "settings": {}}'), 'ERR DKN01', 'nor can anyone while the feature is off');
select is(pg_temp.save(1, 101, format('{"issuer_site_id": "%s", "target": "datev", "format_id": "datev", "settings": {}}', pg_temp.u(301))::jsonb), 'ERR DKX05 profile_taken', 'one active profile per issuer, target and format');
select is(pg_temp.save(1, 101, format('{"issuer_site_id": "%s", "target": "datev", "format_id": "datev", "settings": {}}', pg_temp.u(303))::jsonb), 'ERR DKX05 site_unknown', 'an issuer site that is not the business''s is refused');
select is(pg_temp.save(1, 101, '{"target": "datev", "format_id": "datev", "settings": {"consultant_number": "12345678"}}'), 'ERR DKX05 consultant_number', 'a consultant number is 1 to 7 digits');
select is(pg_temp.save(1, 101, '{"target": "datev", "format_id": "datev", "settings": {"client_number": "abc"}}'), 'ERR DKX05 client_number', 'a client number is digits');
select is(pg_temp.save(1, 101, '{"target": "datev", "format_id": "datev", "settings": {"account_length": 9}}'), 'ERR DKX05 account_length', 'an account length is 4 to 8');
select is(pg_temp.save(1, 101, '{"target": "datev", "format_id": "datev", "settings": {"tax_id": "x"}}'), 'ERR DKX05 settings_unknown', 'a setting the format does not have is refused');
select is(pg_temp.save(1, 101, '{"target": "sage", "format_id": "sage50", "settings": {"x": 1}}'), 'ERR DKX05 settings_unknown', 'a format that keeps no settings keeps none');

-- ── two issuers keep their own ──
select set_config('p.b', pg_temp.save(1, 101, format('{"issuer_site_id": "%s", "target": "datev", "format_id": "datev", "settings": {"consultant_number": "7654321", "client_number": "54321", "account_length": 5}}', pg_temp.u(302))::jsonb), false);
select is((select string_agg(issuer_site_id::text || ':' || (settings ->> 'consultant_number'), ',' order by settings ->> 'consultant_number') from public.accounting_export_profiles where workspace_id = pg_temp.u(101)),
  pg_temp.u(301)::text || ':1234567,' || pg_temp.u(302)::text || ':7654321', 'two issuers keep their own numbers');

-- ── a second export needs no number typed again: the profile answers, the owner changes it for the profile ──
select is(pg_temp.run_as(1, format('select (settings ->> ''client_number'') from public.accounting_export_profiles where id = %L', current_setting('p.a')::jsonb ->> 'id')), '12345',
  'an export reads the numbers kept for its issuer');
select pg_temp.save(1, 101, format('{"id": "%s", "settings": {"consultant_number": "1234567", "client_number": "99999", "account_length": 4}}', current_setting('p.a')::jsonb ->> 'id')::jsonb);
select is((select settings ->> 'client_number' from public.accounting_export_profiles where id = (current_setting('p.a')::jsonb ->> 'id')::uuid), '99999', 'a change of the numbers is kept for the profile');

-- ── the log names the profile ──
select ok(pg_temp.log(1, 101, current_setting('p.a')::jsonb ->> 'id') like '{%', 'an export is logged with the profile it started from');
select is((select count(*)::int from public.book_exports where workspace_id = pg_temp.u(101) and profile_id = (current_setting('p.a')::jsonb ->> 'id')::uuid), 1, 'and the log row holds it');
select is(pg_temp.log(1, 102, current_setting('p.a')::jsonb ->> 'id'), 'ERR DKX05 accounting_export_profile_unknown', 'a profile of another business is refused');

-- ── never deleted, issuer and format never move ──
select is(pg_temp.try(format('delete from public.accounting_export_profiles where id = %L', current_setting('p.a')::jsonb ->> 'id')), 'ERR DKX05 profile_fixed', 'a profile is retired, never deleted');
select is(pg_temp.try(format('update public.accounting_export_profiles set format_id = ''fec'' where id = %L', current_setting('p.a')::jsonb ->> 'id')), 'ERR DKX05 profile_fixed', 'and its format never moves');

select * from finish();
rollback;
