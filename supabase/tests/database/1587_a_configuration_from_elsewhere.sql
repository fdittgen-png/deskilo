-- SPDX-License-Identifier: AGPL-3.0-or-later
-- A configuration from another country or in another currency: what can be used here arrives, and the preview names what does
-- not, before anything is written. A thing whose tax rate does not exist here arrives without it and is named; what stands
-- here under the same name keeps its own rate. Of a rate that stands twice the one in use arrives, a package on a rate that
-- was switched off is deployed and taken back, and the inspection knows every field of a plan. Rolled back.
begin;
select plan(33);

create function pg_temp.u() returns uuid language sql immutable as $$ select '00000000-0000-4000-8000-000000015870'::uuid $$;
create function pg_temp.id(p text) returns uuid language sql as $$ select current_setting('t.' || p)::uuid $$;
-- [p_sql] as the owner: what it answers, or the code of its refusal
create function pg_temp.as_owner(p_sql text) returns jsonb language plpgsql as $f$
declare v jsonb;
begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  execute 'set local role authenticated';
  begin execute p_sql into v;
  exception when others then v := to_jsonb('ERR ' || sqlstate || ' ' || sqlerrm); end;
  reset role;
  perform set_config('request.jwt.claims', '', true);
  return v;
end $f$;
-- what an answer leaves out, as "part code name", without the prices nobody stated
create function pg_temp.out_of(p jsonb) returns text language sql as $$
  select coalesce(string_agg(x, ', ' order by x collate "C"), 'nothing') from (
    select distinct concat_ws(' ', e->>'entity', e->>'code', e->>'name') as x from jsonb_array_elements(p->'refused') e where e->>'code' <> 'price') y $$;
-- the part [p_group] of a preview: its state, and the rows it changes by kind of row
create function pg_temp.part(p jsonb, p_group text) returns text language sql as $$
  select concat_ws(': ', g->>'state', (select string_agg(x, ', ' order by x collate "C") from (
      select (i->>'entity') || ' ' || coalesce(i->>'reason', i->>'op') || ' ' || count(*) as x from jsonb_array_elements(g->'items') i group by i->>'entity', coalesce(i->>'reason', i->>'op')) y))
    from jsonb_array_elements(p->'groups') g where g->>'group' = p_group $$;
create function pg_temp.business(p_key text, p_country text, p_currency text, p_environment text default 'dev') returns void language plpgsql as $f$
begin
  perform set_config('t.' || p_key, pg_temp.as_owner(format('select to_jsonb(public.create_workspace(%L, %L, %L, ''Europe/Paris'', %L, false, null))', 'Elsewhere ' || p_key, p_country, p_currency, p_environment)) #>> '{}', true);
  update public.workspaces set feature_flags = coalesce(feature_flags, '{}') || '{"workspaceLibrary": true, "sessions": true, "sessionPasses": true, "environmentPairs": true, "deployments": true, "meetingRooms": true, "parking": true}' where id = pg_temp.id(p_key);
end $f$;
create function pg_temp.saves(p_key text, p_name text) returns void language plpgsql as $f$
begin
  perform set_config('t.' || p_name, pg_temp.as_owner(format('select to_jsonb(public.save_workspace_as_template(%L, %L, ''Saved'', '''', ''private''))', pg_temp.id(p_key), p_name)) #>> '{}', true);
end $f$;
create function pg_temp.shows(p_key text, p_template text, p_groups text default 'null') returns jsonb language sql as $$
  select pg_temp.as_owner(format('select public.preview_workspace_template(%L, %L, %s)', pg_temp.id(p_key), pg_temp.id(p_template), p_groups)) $$;
create function pg_temp.takes_it(p_key text, p_template text, p_groups text default 'null') returns jsonb language sql as $$
  select pg_temp.as_owner(format('select public.apply_workspace_template(%L, %L, %s)', pg_temp.id(p_key), pg_temp.id(p_template), p_groups)) $$;
-- what holds a tax rate here, each with the rate
create function pg_temp.rated(p_key text) returns text language sql as $$
  select coalesce(string_agg(x.name || ' ' || coalesce(r.label || case when r.active then '' else ' off' end, '-'), ', ' order by x.name collate "C"), 'nothing') from (
      select name, vat_rate_id from public.packages where workspace_id = pg_temp.id(p_key) and name ~ '^E '
      union all select name, vat_rate_id from public.credit_products where workspace_id = pg_temp.id(p_key) and name ~ '^E '
      union all select name, vat_rate_id from public.accessories where workspace_id = pg_temp.id(p_key) and name ~ '^E '
      union all select name, vat_rate_id from public.services where workspace_id = pg_temp.id(p_key) and name ~ '^E '
      union all select 'subscription', subscription_vat_rate_id from public.workspaces where id = pg_temp.id(p_key)) x
    left join public.vat_rates r on r.id = x.vat_rate_id $$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values (pg_temp.u(), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'elsewhere@deskilo.test', '', now(), now(), now());
select pg_temp.business(k, c, m, e) from (values ('paris', 'FR', 'EUR', 'dev'), ('lyon', 'FR', 'EUR', 'dev'), ('nantes', 'FR', 'EUR', 'prod'), ('berlin', 'DE', 'EUR', 'dev'),
  ('bonn', 'DE', 'EUR', 'dev'), ('kiel', 'DE', 'EUR', 'dev'), ('leeds', 'GB', 'GBP', 'dev')) v(k, c, m, e);

-- a house in Paris: everything that can hold a rate, rooms to hire, a charging place, and a fee of its own for each
do $$
declare s uuid := pg_temp.id('paris'); v_vat uuid; v_level uuid; v_office uuid; v_parking uuid; v_desk uuid; v_bay uuid; v_screen uuid; v_seat uuid;
begin
  insert into public.vat_rates (workspace_id, label, percent, category, is_default) values (s, 'TVA maison', 20, 'S', false) returning id into v_vat;
  insert into public.packages (workspace_id, name, days, price_cents, vat_rate_id) values (s, 'E Ten days', 10, 15000, v_vat), (s, 'E Twenty days', 20, 28000, v_vat);
  insert into public.credit_products (workspace_id, name, half_days, price_cents, vat_rate_id) values (s, 'E Prepaid card', 10, 9000, v_vat);
  insert into public.accessories (workspace_id, name, supplement_cents, vat_rate_id) values (s, 'E Screen', 300, v_vat) returning id into v_screen;
  insert into public.services (workspace_id, name, price_cents, active, vat_rate_id) values (s, 'E Coffee', 250, true, v_vat);
  update public.workspaces set subscription_vat_rate_id = v_vat where id = s;
  insert into public.levels (workspace_id, name) values (s, 'Ground') returning id into v_level;
  insert into public.offices (workspace_id, level_id, name, x, y, w, h) values (s, v_level, 'Studio A', 0, 0, 4, 4) returning id into v_office;
  insert into public.desks (workspace_id, office_id, name, x, y, w, h) values (s, v_office, 'Table 1', 0, 0, 2, 2) returning id into v_desk;
  insert into public.seats (workspace_id, desk_id, name, x, y, resource_kind, capacity, slot_minutes) values (s, v_desk, 'Meeting room', 0, 0, 'room', 6, 30);
  insert into public.offices (workspace_id, level_id, name, x, y, w, h, area_kind) values (s, v_level, 'Yard', 6, 0, 4, 4, 'parking') returning id into v_parking;
  insert into public.desks (workspace_id, office_id, name, x, y, w, h) values (s, v_parking, 'Row', 6, 0, 2, 2) returning id into v_bay;
  insert into public.seats (workspace_id, desk_id, name, x, y, resource_kind, parking_kind) values (s, v_bay, 'Bay 1', 6, 0, 'parking', 'ev') returning id into v_seat;
  insert into public.charging_stations (workspace_id, seat_id, name, connector, power_kw, accessory_id) values (s, v_seat, 'Plug', 'type2', 11, v_screen);
  insert into public.space_rental_fees (workspace_id, office_id, unit, fee_cents) values (s, v_office, 'day', 9000);
end $$;
select pg_temp.saves('paris', 'house');

-- ── a plan with a room, a parking place and a charging station ──
select is(pg_temp.as_owner(format('select public.inspect_workspace_template(%L)', pg_temp.id('house'))) ->> 'status', 'ok', 'the inspection knows every field of it');
select is((select string_agg(distinct w->>'path', ', ') from jsonb_array_elements(public.template_walk_payload('{}', public.export_floor_plan(pg_temp.id('paris')))) w where w->>'problem' = 'unknown_field'), null,
  'and every field a plan is exported with');
select is((select string_agg(distinct e.value->>'table' || '.' || c, ', ') from jsonb_array_elements(public.configuration_row_spec()) e,
    lateral (select jsonb_array_elements_text(e.value->'columns') as c union select jsonb_object_keys(coalesce(e.value->'refs', '{}')) union select jsonb_object_keys(coalesce(e.value->'vat', '{}'))) f
   where not exists (select 1 from jsonb_array_elements(public.template_field_registry()) r where r->>'id' like 'tables.' || (e.value->>'table') || '[].' || c || '%')), null,
  'and every field of every list');

-- ── from France to Germany ──
insert into public.vat_rates (workspace_id, label, percent, category, is_default) values (pg_temp.id('berlin'), 'MwSt Haus', 19, 'S', false);
insert into public.packages (workspace_id, name, days, price_cents, vat_rate_id)
  select pg_temp.id('berlin'), 'E Ten days', 5, 9900, r.id from public.vat_rates r where r.workspace_id = pg_temp.id('berlin') and r.label = 'MwSt Haus';
select set_config('t.names', 'accessories vat_rate E Screen, credit_products vat_rate E Prepaid card, packages vat_rate E Ten days, packages vat_rate E Twenty days, services vat_rate E Coffee, vat country', true);
select set_config('t.before', pg_temp.shows('berlin', 'house')::text, true);
select is(pg_temp.out_of(current_setting('t.before')::jsonb), current_setting('t.names'), 'the preview names each thing that arrives without its rate');
select is((select string_agg(distinct (e->>'entity') || ' ' || (e->>'group'), ', ' order by (e->>'entity') || ' ' || (e->>'group')) from jsonb_array_elements(current_setting('t.before')::jsonb->'refused') e),
  'accessories space, credit_products pricing_credits, packages pricing_credits, services pricing_credits, vat pricing_credits', 'and the part it belongs to');
select is((select count(*)::int from jsonb_array_elements(current_setting('t.before')::jsonb->'groups') g, jsonb_array_elements(g->'items') i where i->>'entity' = 'vat'), 0, 'no French rate is promised');
select is(pg_temp.out_of(pg_temp.takes_it('berlin', 'house')), current_setting('t.names'), 'the answer names the same');
select is(pg_temp.rated('berlin'), 'E Coffee -, E Prepaid card -, E Screen -, E Ten days MwSt Haus, E Twenty days -, subscription -', 'they arrive without a rate, and the package that was there keeps its own');
select is((select days from public.packages where workspace_id = pg_temp.id('berlin') and name = 'E Ten days'), 10, 'the rest of that package is the one that came');
select is(pg_temp.part(pg_temp.shows('berlin', 'house'), 'pricing_credits'), 'matching', 'asked again it is already the same');

select is(pg_temp.out_of(pg_temp.takes_it('bonn', 'house', $$array['space']$$)), 'accessories vat_rate E Screen', 'the plan alone: its screen arrives without the rate');
select is(pg_temp.rated('bonn'), 'E Screen -, subscription -', 'and nothing of the prices');
select is(pg_temp.out_of(pg_temp.as_owner(format('select public.import_workspace_configuration(%L, public.export_workspace_configuration(%L), ''merge'')', pg_temp.id('kiel'), pg_temp.id('paris')))),
  'accessories vat_rate E Screen, credit_products vat_rate E Prepaid card, packages vat_rate E Ten days, packages vat_rate E Twenty days, services vat_rate E Coffee, space_rental unlinked Ground/Studio A · day, vat country',
  'a file says the same');
select set_config('t.made', pg_temp.as_owner(format(
    'select public.create_business_v1(gen_random_uuid(), ''Elsewhere new'', ''DE'', ''EUR'', ''Europe/Berlin'', ''dev'', false, %L, ''{}'', %L, null, ''{"regime": "vat_registered", "rates": [{"label": "MwSt neu", "percent": 19, "category": "S", "is_default": true}]}'')',
    pg_temp.id('house'), (select jsonb_build_object('kind', b.code, 'more_kinds', '', 'profile_version', b.profile_version, 'profile_digest', b.profile_digest, 'flags', b.feature_profile) from public.business_kinds b where b.code = 'coworking'))) ->> 'workspace_id', true);
select is((select pg_temp.out_of(a.result) from public.workspace_template_applications a where a.workspace_id = pg_temp.id('made')), current_setting('t.names'), 'and so does a business made from it');
select is(pg_temp.as_owner(format('select public.import_workspace_configuration(%L, ''{"workspace": {}, "tables": {"packages": [{"name": "E Odd", "days": 1, "price_cents": 1, "vat_rate": "Nobody"}]}}'', ''merge'')', pg_temp.id('kiel'))) #>> '{}' ~ '^ERR DKG11', true,
  'a configuration that does not say its country and names an unknown rate is refused as before');

-- ── within France ──
select is(pg_temp.out_of(pg_temp.shows('lyon', 'house', $$array['space']$$)), 'accessories vat_rate E Screen', 'the plan alone in the same country: the rate belongs to the prices, and is named');
select is(pg_temp.out_of(pg_temp.shows('lyon', 'house')), 'nothing', 'with the prices it comes along');
select is(pg_temp.out_of(pg_temp.takes_it('lyon', 'house')), 'nothing', 'as it does');
select is(pg_temp.rated('lyon'), 'E Coffee TVA maison, E Prepaid card TVA maison, E Screen TVA maison, E Ten days TVA maison, E Twenty days TVA maison, subscription TVA maison', 'each with its rate');

-- ── in pounds, with fees of its own ──
update public.fee_bands set fee_cents = 7777 where workspace_id = pg_temp.id('leeds');
select set_config('t.before', pg_temp.shows('leeds', 'house')::text, true);
select is(pg_temp.part(current_setting('t.before')::jsonb, 'pricing_credits'), 'new: services add 1, space_rental currency 1',
  'of the prices only the service arrives, the rent of a room is named, and the own fees hold nothing back');
select is(pg_temp.out_of(current_setting('t.before')::jsonb), 'accessories currency, credit_products currency, floor_plan unlinked Bay 1, packages currency, services currency E Coffee, services vat_rate E Coffee, tariffs currency, vat country',
  'what stays out is named before');
select is(pg_temp.out_of(pg_temp.takes_it('leeds', 'house')), (select string_agg(x, ', ' order by x collate "C") from unnest(string_to_array(pg_temp.out_of(current_setting('t.before')::jsonb), ', ') || 'space_rental currency Ground/Studio A · day'::text) x), 'and after, with the rent the comparison shows');
select is((select concat_ws(' ', name, accessory_id, active) from public.charging_stations where workspace_id = pg_temp.id('leeds')), 'Plug f', 'the charging place whose accessory did not arrive is there and switched off: it would be free');
select is(pg_temp.part(pg_temp.shows('leeds', 'house'), 'pricing_credits'), 'matching: space_rental currency 1', 'asked again it is already the same, and the rent is named again');
select is((select string_agg(distinct fee_cents::text, ',') from public.fee_bands where workspace_id = pg_temp.id('leeds')), '7777', 'its own fees stand');
select is((select count(*)::int from public.workspace_template_applications a, jsonb_array_elements(a.change_set) g, jsonb_array_elements(g->'items') i
            where a.workspace_id = pg_temp.id('leeds') and i->>'entity' in ('vat', 'packages', 'credit_products', 'tariffs', 'accessories')), 0, 'the record of it holds nothing that never came');

-- ── a rate that was switched off ──
update public.workspaces set pair_id = '00000000-0000-4000-8000-0000000158f1' where id in (pg_temp.id('lyon'), pg_temp.id('nantes'));
update public.vat_rates set active = false where workspace_id = pg_temp.id('lyon') and label = 'TVA maison';
insert into public.vat_rates (workspace_id, label, percent, category, is_default, active) values (pg_temp.id('nantes'), 'Ancien', 10, 'S', false, true);
insert into public.packages (workspace_id, name, days, price_cents, vat_rate_id) select pg_temp.id('nantes'), 'E Own', 3, 4000, r.id from public.vat_rates r where r.workspace_id = pg_temp.id('nantes') and r.label = 'Ancien';
update public.vat_rates set active = false where workspace_id = pg_temp.id('nantes') and label = 'Ancien';
select is((select string_agg(k, ', ' order by k collate "C") from jsonb_array_elements(pg_temp.as_owner(format('select public.preview_deployment(%L, %L, array[''packages''])', pg_temp.id('lyon'), pg_temp.id('nantes')))->'entities') e, jsonb_array_elements_text(e->'details') k),
  '+E Ten days, +E Twenty days, -E Own', 'the preview of the deployment');
select set_config('t.sent', pg_temp.as_owner(format('select public.deploy_entities(%L, %L, array[''packages''])', pg_temp.id('lyon'), pg_temp.id('nantes')))::text, true);
select is(pg_temp.out_of(current_setting('t.sent')::jsonb), 'packages vat_rate E Ten days, packages vat_rate E Twenty days', 'the packages are deployed, and the missing rate is named');
select is(pg_temp.rated('nantes'), 'E Own Ancien off, E Ten days -, E Twenty days -, subscription -', 'without the rate');
select is(pg_temp.as_owner(format('select to_jsonb(public.rollback_deployment(%L)::text)', current_setting('t.sent')::jsonb->>'id')) #>> '{}', '', 'and taken back');
select is((select string_agg(name || ' ' || active, ', ' order by name) from public.packages where workspace_id = pg_temp.id('nantes') and name ~ '^E '), 'E Own true, E Ten days false, E Twenty days false', 'the package that was there stands again, on the rate it had');

-- ── a rate that stands twice ──
insert into public.vat_rates (workspace_id, label, percent, category, is_default, active, created_at)
  select workspace_id, label, percent, category, false, false, created_at + interval '1 day' from public.vat_rates where workspace_id = pg_temp.id('paris') and label = 'TVA maison';
select pg_temp.saves('paris', 'twice');
update public.workspace_templates t set configuration = jsonb_set(configuration, '{tables,vat_rates}', (select jsonb_agg(e order by (e->>'active')::boolean desc) from jsonb_array_elements(configuration->'tables'->'vat_rates') e))
 where id = pg_temp.id('twice');
select pg_temp.business('metz', 'FR', 'EUR');
select is(pg_temp.out_of(pg_temp.takes_it('metz', 'twice')), 'nothing', 'the one switched off comes last, and nothing is refused');
select is(pg_temp.rated('metz'), 'E Coffee TVA maison, E Prepaid card TVA maison, E Screen TVA maison, E Ten days TVA maison, E Twenty days TVA maison, subscription TVA maison', 'everything holds the rate in use');

select * from finish();
rollback;
