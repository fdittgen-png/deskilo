-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4658: saving the VAT rates switches off a rate the save no longer names and keeps its row (past documents name it);
-- the next save that does not name it leaves it off, a new rate is inserted once and found by its id the next time,
-- and someone without the billing right changes nothing. A rate that is added again under the name, the percentage and the
-- category it had is the row it was, so what holds it stays taxed; a rate that ended stays as it ended; and one rate is the
-- default, whatever else has its name and its percentage. Rolled back.
begin;
select plan(31);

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
-- a rate as the app sends it: undated and replacing none unless [p_more] says so
create function pg_temp.sent(p_label text, p_percent numeric, p_more jsonb default '{}') returns jsonb language sql immutable as $f$
  select jsonb_build_object('label', p_label, 'percent', p_percent, 'category', 'S', 'is_default', false, 'group_key', 'standard', 'outside_base', false,
    'exemption_reason', '', 'active', true, 'valid_from', '1900-01-01', 'valid_to', null, 'supersedes_id', '') || p_more
$f$;
-- every row, the ended ones with their end
create function pg_temp.rows() returns text language sql as $f$
  select string_agg(label || ' ' || trim_scale(percent) || case when active then '' else ' off' end || case when valid_to is null then '' else ' ended' end
                    || case when is_default then '*' else '' end, ', ' order by valid_from, percent desc, label, valid_to nulls last)
    from public.vat_rates where workspace_id = pg_temp.u(101)
$f$;
-- the percentage the service [p_name] is charged with today; null when its rate is not in use
create function pg_temp.charged(p_name text) returns numeric language sql as $f$
  select trim_scale(public.vat_rate_percent_at(s.vat_rate_id, public.workspace_today(s.workspace_id)))
    from public.services s where s.workspace_id = pg_temp.u(101) and s.name = p_name
$f$;
create temp table was (id uuid primary key);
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

-- ── a rate that is added again ──
delete from public.vat_rates where workspace_id = pg_temp.u(101);
do $$ begin perform pg_temp.save(1, jsonb_build_array(pg_temp.sent('Standard', 20, '{"is_default": true}'), pg_temp.sent('Reduced', 5.5, '{"group_key": "reduced"}'))); end $$;
insert into was select id from public.vat_rates where workspace_id = pg_temp.u(101);
insert into public.services (workspace_id, name, price_cents, vat_rate_id) select workspace_id, label || ' service', 1000, id from public.vat_rates where workspace_id = pg_temp.u(101);

-- the default is taken off the list and added again, in one save
select is(pg_temp.save(1, jsonb_build_array(pg_temp.sent('Reduced', 5.5, jsonb_build_object('id', pg_temp.id_of('Reduced'))), pg_temp.sent('Standard', 20, '{"is_default": true}'))),
          '', 'the default is removed and added again');
select is(pg_temp.rows(), 'Standard 20*, Reduced 5.5', 'and stands once, the default');
-- in two saves, with the reduced one as the default between them
select is(pg_temp.save(1, jsonb_build_array(pg_temp.sent('Reduced', 5.5, jsonb_build_object('id', pg_temp.id_of('Reduced'), 'is_default', true)))), '', 'it is removed');
select is(pg_temp.charged('Standard service'), null, 'then what holds it has no rate in use');
select is(pg_temp.save(1, jsonb_build_array(pg_temp.sent('Reduced', 5.5, jsonb_build_object('id', pg_temp.id_of('Reduced'))), pg_temp.sent('Standard', 20, '{"is_default": true}'))),
          '', 'and added again later');
select is(pg_temp.rows(), 'Standard 20*, Reduced 5.5', 'it stands once, the default');
select is(pg_temp.charged('Standard service'), 20::numeric, 'and what holds it is taxed again');

-- every rate is removed and the usual ones are put back
select is(pg_temp.save(1, '[]'), '', 'all rates are removed');
select is(pg_temp.save(1, jsonb_build_array(pg_temp.sent('Standard', 20, '{"is_default": true}'), pg_temp.sent('Reduced', 5.5))), '', 'and the usual ones put back');
select is(pg_temp.rows(), 'Standard 20*, Reduced 5.5', 'each stands once, one is the default');
select is((select count(*)::int from public.vat_rates r join was w on w.id = r.id where r.active), 2, 'and they are the rows they were');

-- several rows of one name, all off: the latest was the last in use, so what was sold since holds it
insert into public.vat_rates (workspace_id, label, percent, category, is_default, active, created_at)
select pg_temp.u(101), 'Twice', 7, 'S', false, d = 1, now() - make_interval(days => d) from generate_series(1, 3) d;
insert into public.services (workspace_id, name, price_cents, vat_rate_id)
select workspace_id, 'Twice service', 1000, id from public.vat_rates where workspace_id = pg_temp.u(101) and label = 'Twice' and active;
do $$
declare v_named jsonb := jsonb_build_array(pg_temp.sent('Standard', 20, jsonb_build_object('id', pg_temp.id_of('Standard'), 'is_default', true)),
  pg_temp.sent('Reduced', 5.5, jsonb_build_object('id', pg_temp.id_of('Reduced'))));
begin
  perform pg_temp.save(1, v_named);
  perform pg_temp.save(1, v_named || pg_temp.sent('Twice', 7));
end
$$;
select is((select count(*)::int from public.vat_rates where workspace_id = pg_temp.u(101) and label = 'Twice' and active), 1, 'a rate that left several rows is in use once when it is added again');
select is(pg_temp.charged('Twice service'), 7::numeric, 'and it is the row that what was sold last holds');
delete from public.services where workspace_id = pg_temp.u(101) and name = 'Twice service';
delete from public.vat_rates where workspace_id = pg_temp.u(101) and label = 'Twice';

-- changed by law and changed back: what ended is history, the old percentage is a rate of its own
do $$
declare v_day date := public.workspace_today(pg_temp.u(101));
begin
  perform pg_temp.save(1, jsonb_build_array(pg_temp.sent('Standard', 20, jsonb_build_object('id', pg_temp.id_of('Standard'), 'valid_to', v_day - 20)),
    pg_temp.sent('Reduced', 5.5, jsonb_build_object('id', pg_temp.id_of('Reduced'))),
    pg_temp.sent('Lowered', 16, jsonb_build_object('is_default', true, 'valid_from', v_day - 20, 'supersedes_id', pg_temp.id_of('Standard')))));
end
$$;
select is(pg_temp.save(1, jsonb_build_array(
    pg_temp.sent('Standard', 20, jsonb_build_object('id', pg_temp.id_of('Standard'), 'valid_to', public.workspace_today(pg_temp.u(101)) - 20)),
    pg_temp.sent('Reduced', 5.5, jsonb_build_object('id', pg_temp.id_of('Reduced'))),
    pg_temp.sent('Lowered', 16, jsonb_build_object('id', pg_temp.id_of('Lowered'), 'valid_from', public.workspace_today(pg_temp.u(101)) - 20,
      'valid_to', public.workspace_today(pg_temp.u(101)) - 5, 'supersedes_id', pg_temp.id_of('Standard'))),
    pg_temp.sent('Standard', 20, jsonb_build_object('is_default', true, 'valid_from', public.workspace_today(pg_temp.u(101)) - 5, 'supersedes_id', pg_temp.id_of('Lowered'))))),
          '', 'a rate is lowered by law and later raised to what it was');
select is(pg_temp.rows(), 'Standard 20 ended, Reduced 5.5, Lowered 16 ended, Standard 20*', 'the old one stays ended, and the new one alone is the default');
select is(pg_temp.charged('Standard service'), 20::numeric, 'what holds the old one follows it');
-- the one in force is added again: it is found among the two of its name, and starts on the day it started
select is(pg_temp.save(1, jsonb_build_array(pg_temp.sent('Reduced', 5.5, jsonb_build_object('id', pg_temp.id_of('Reduced'))), pg_temp.sent('Standard', 20, '{"is_default": true}'))),
          '', 'the one in force is added again');
select is(pg_temp.rows(), 'Standard 20 off ended, Reduced 5.5, Lowered 16 off ended, Standard 20*', 'it is the row it was, from the day it started');

-- a rate of another category is another rate, and so are two of one list
do $$ begin perform pg_temp.save(1, jsonb_build_array(pg_temp.sent('Standard', 20, '{"is_default": true}'), pg_temp.sent('Standard', 20), pg_temp.sent('Reduced', 5.5, '{"category": "E"}'))); end $$;
select is((select string_agg(label || ' ' || category || case when is_default then '*' else '' end, ', ' order by label desc, category, is_default desc)
             from public.vat_rates where workspace_id = pg_temp.u(101) and active and valid_to is null), 'Standard S*, Standard S, Reduced E',
          'another category is another rate, and two of one list stay two');

select is(pg_temp.save(1, jsonb_build_array(pg_temp.sent('Standard', 20))), 'ERR DKN02', 'a list without a default is refused by its code');
select is(pg_temp.save(1, '{}'), 'ERR DKN02', 'and so is what is no list');
select is((select count(*) from public.vat_rates where workspace_id = pg_temp.u(101) and active and valid_to is null), 3::bigint, 'which changes nothing');

select is(pg_temp.save(2, '[{"label": "Zero", "percent": 0, "is_default": true}]'), 'ERR DKN01',
          'a member without the billing right changes no rate');

select * from finish();
rollback;
