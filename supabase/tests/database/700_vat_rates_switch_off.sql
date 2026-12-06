-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4658: saving the VAT rates switches off a rate the save no longer names and keeps its row (past documents name it);
-- the next save that does not name it leaves it off, a new rate is inserted once and found by its id the next time,
-- and someone without the billing right changes nothing. Rolled back.
begin;
select plan(9);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00004658' || lpad(n::text, 4, '0'))::uuid;
$$;
create function pg_temp.run_as(n int, p_sql text) returns text language plpgsql as $f$
declare v text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  execute 'set local role authenticated';
  begin
    execute p_sql into v;
  exception when others then
    v := 'ERR ' || sqlstate;
  end;
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  return coalesce(v, 'null');
end $f$;
create function pg_temp.save(n int, p_rates jsonb) returns text language sql as $f$
  select pg_temp.run_as(n, format('select public.set_vat_rates(%L, %L)::text', pg_temp.u(101), p_rates))
$f$;
create function pg_temp.rates() returns text language sql as $f$
  select string_agg(label || ':' || case when active then 'on' else 'off' end || case when is_default then '*' else '' end,
                    ',' order by label)
    from public.vat_rates where workspace_id = pg_temp.u(101)
$f$;
create function pg_temp.id_of(p_label text) returns text language sql as $f$
  select id::text from public.vat_rates where workspace_id = pg_temp.u(101) and label = p_label
$f$;
grant execute on all functions in schema pg_temp to authenticated;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'vat4658-' || n || '@example.test',
       '', now(), now(), now() from generate_series(1, 2) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags) values
  (pg_temp.u(101), 'VAT rates', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"vatManagement": true}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active', '2026-01-01');

select is(pg_temp.save(1, '[{"label": "Standard", "percent": 20, "is_default": true}, {"label": "Reduced", "percent": 10}]'),
          '', 'the owner saves two rates');
select is(pg_temp.rates(), 'Reduced:on,Standard:on*', 'both are in force, the standard one the default');

-- the editor saves without the reduced rate: it is switched off, and its row stays
select is(pg_temp.save(1, jsonb_build_array(jsonb_build_object('id', pg_temp.id_of('Standard'), 'label', 'Standard',
          'percent', 20, 'is_default', true))), '', 'a save that no longer names a rate');
select is(pg_temp.rates(), 'Reduced:off,Standard:on*', 'switches it off and keeps it for the documents that name it');

-- the next visit saves what it shows (the rates in force): the removed rate stays off
select is(pg_temp.save(1, jsonb_build_array(jsonb_build_object('id', pg_temp.id_of('Standard'), 'label', 'Standard',
          'percent', 20, 'is_default', true))), '', 'the next save of the rates in force');
select is(pg_temp.rates(), 'Reduced:off,Standard:on*', 'leaves the removed rate off');

-- a rate added in a visit is inserted once; the save after it names it by its id
do $$
begin
  perform pg_temp.save(1, jsonb_build_array(
    jsonb_build_object('id', pg_temp.id_of('Standard'), 'label', 'Standard', 'percent', 20, 'is_default', true),
    jsonb_build_object('label', 'Super reduced', 'percent', 2.1)));
  perform pg_temp.save(1, jsonb_build_array(
    jsonb_build_object('id', pg_temp.id_of('Standard'), 'label', 'Standard', 'percent', 20, 'is_default', true),
    jsonb_build_object('id', pg_temp.id_of('Super reduced'), 'label', 'Super reduced', 'percent', 2.1)));
end
$$;
select is((select count(*)::int from public.vat_rates where workspace_id = pg_temp.u(101) and label = 'Super reduced'), 1,
          'a rate added once and saved twice is one rate');
select is(pg_temp.rates(), 'Reduced:off,Standard:on*,Super reduced:on', 'in force beside the standard one');

select is(pg_temp.save(2, '[{"label": "Zero", "percent": 0, "is_default": true}]'), 'ERR DKN01',
          'a member without the billing right changes no rate');

select * from finish();
rollback;
