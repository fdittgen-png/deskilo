-- SPDX-License-Identifier: AGPL-3.0-or-later
-- A shop, a practice and a house saved and started again have the same lists, and nothing of a person or an account.
-- One business holds the lists of all three; it is saved, applied to an empty one, and applied again.
begin;
select plan(45);

create or replace function pg_temp.act_as(p_user uuid) returns void language plpgsql as $act$
begin
  perform set_config('request.jwt.claims', json_build_object('sub', p_user, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
end
$act$;
create or replace function pg_temp.id(p text) returns uuid language sql as $$ select current_setting('deskilo.lists.' || p)::uuid $$;
-- the entries of an answer with this code, by part and name
create or replace function pg_temp.named(p_result jsonb, p_code text) returns text language sql as $$
  select coalesce(string_agg((e->>'entity') || ':' || coalesce(e->>'name', ''), ',' order by ((e->>'entity') || ':' || coalesce(e->>'name', '')) collate "C"), '')
    from jsonb_array_elements(coalesce(p_result->'refused', '[]'::jsonb)) e where e->>'code' = p_code
$$;
-- the rows of one list without what is each business's own: the keys, and what a key stands for
create or replace function pg_temp.list(p_business text, p_table text) returns jsonb language sql security definer as $$
  select coalesce(jsonb_agg(x order by x::text collate "C"), '[]'::jsonb) from (
    select e.value - array['row_key', 'group', 'parent', 'item', 'values', 'product', 'class_room', 'dimension'] as x
      from jsonb_array_elements(public.configuration_rows_export(pg_temp.id(p_business), p_table)) e) y $$;
-- everything of a business that the lists hold, with the ids, to see that a second time changes nothing
create or replace function pg_temp.standing(p_business text) returns text language plpgsql security definer as $$
declare v_out text := ''; v_one text; v_t text;
begin
  for v_t in select e.value->>'table' from jsonb_array_elements(public.configuration_row_spec()) e union all select 'item_variant_values' union all select 'session_settings' loop
    execute format('select coalesce(string_agg(to_jsonb(t)::text, %L order by to_jsonb(t)::text), %L) from public.%I t where workspace_id = $1%s', ',', '-', v_t,
      -- the products that mirror the fee bands count their own writes, whatever travels
      case v_t when 'session_entitlement_products' then ' and t.legacy is null' else '' end) into v_one using pg_temp.id(p_business);
    v_out := v_out || v_t || v_one;
  end loop;
  return md5(v_out);
end $$;
grant execute on all functions in schema pg_temp to authenticated;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select ('00000000-0000-4000-8000-00000000165' || n)::uuid, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'lists-' || n || '@deskilo.test', '', now(), now(), now() from generate_series(4, 6) n;
update public.profiles set display_name = 'Mireille Castagnou' where id = '00000000-0000-4000-8000-000000001654';

select pg_temp.act_as('00000000-0000-4000-8000-000000001654');
do $$ begin perform set_config('deskilo.lists.from', public.create_workspace('Shop Un', 'FR', 'EUR', 'Europe/Paris', 'dev', false, null)::text, false); end $$;
reset role;
select pg_temp.act_as('00000000-0000-4000-8000-000000001655');
do $$ begin perform set_config('deskilo.lists.same', public.create_workspace('Shop Deux', 'FR', 'EUR', 'Europe/Paris', 'dev', false, null)::text, false); end $$;
reset role;
select pg_temp.act_as('00000000-0000-4000-8000-000000001656');
do $$ begin perform set_config('deskilo.lists.abroad', public.create_workspace('Shop Three', 'GB', 'GBP', 'Europe/London', 'dev', false, null)::text, false); end $$;
reset role;

update public.workspaces set feature_flags = coalesce(feature_flags, '{}') || '{"workspaceLibrary": true, "sessions": true, "sessionPasses": true, "configurableSettings": true}'
 where id in (pg_temp.id('from'), pg_temp.id('same'), pg_temp.id('abroad'));
update public.workspaces set whatsapp_group = 'https://chat.whatsapp.com/OwnOfTheFirst' where id = pg_temp.id('from');
update public.workspaces set whatsapp_group = 'https://chat.whatsapp.com/OwnOfTheSecond' where id = pg_temp.id('same');

do $$
declare s uuid := pg_temp.id('from'); v_group uuid; v_sub uuid; v_item uuid; v_dim uuid; v_red uuid; v_big uuid; v_dim2 uuid; v_var uuid;
  v_level uuid; v_office uuid; v_desk uuid; v_seat uuid; v_room uuid; v_teacher uuid; v_pass uuid; v_vat uuid;
begin
  insert into public.vat_rates (workspace_id, label, percent, category, is_default) values (s, 'Shop rate', 20, 'S', false) returning id into v_vat;
  insert into public.workspace_units (workspace_id, code, label, dimension, factor_num, factor_den) values (s, 'crate_x', 'Crate', 'count', 24, 1), (s, 'pallet_x', 'Pallet', 'count', 480, 1);
  insert into public.unit_conversions (workspace_id, from_unit, to_unit, factor_num, factor_den, authored) values (s, 'pallet_x', 'crate_x', 20, 1, true)
    on conflict do nothing;
  insert into public.item_groups (workspace_id, name, vat_rate_id, target_margin_bps, default_sale_price_cents) values (s, 'Drinks', v_vat, 3000, 250) returning id into v_group;
  insert into public.item_groups (workspace_id, name, parent_id, min_age) values (s, 'Beer', v_group, 16) returning id into v_sub;
  insert into public.services (workspace_id, name, price_cents, group_id) values (s, 'House lager', 300, v_sub) returning id into v_item;
  insert into public.item_units (workspace_id, item_id, unit, factor_num, factor_den, default_purchase, price_cents) values (s, v_item, 'crate_x', 24, 1, true, 6000);
  insert into public.item_dimensions (workspace_id, name) values (s, 'Colour') returning id into v_dim;
  insert into public.item_dimensions (workspace_id, name) values (s, 'Size') returning id into v_dim2;
  insert into public.item_dimension_values (workspace_id, dimension_id, label) values (s, v_dim, 'Red') returning id into v_red;
  insert into public.item_dimension_values (workspace_id, dimension_id, label) values (s, v_dim2, 'Big') returning id into v_big;
  insert into public.item_variants (workspace_id, item_id, canonical, price_cents)
    values (s, v_item, (select string_agg(k || ':' || v, ',' order by k) from (values (v_dim::text, v_red::text), (v_dim2::text, v_big::text)) x(k, v)), 350) returning id into v_var;
  insert into public.item_variant_values (workspace_id, variant_id, dimension_id, value_id) values (s, v_var, v_dim, v_red), (s, v_var, v_dim2, v_big);
  insert into public.expense_categories (workspace_id, code, label, vat_rate_percent, deductible_percent) values (s, 'glassware', 'Glassware', 20, 80);
  insert into public.customer_groups (workspace_id, code, name) values (s, 'TRADE', 'Trade customers');
  insert into public.payment_term_profiles (workspace_id, code, label, due_days, end_of_month, recovery_indemnity_minor) values (s, 'p_trade', 'Trade 45', 45, true, 4000);
  insert into public.charge_codes (workspace_id, code, label, auto, amount_minor, free_from_minor) values (s, 'SHIP', 'Shipping', 'per_order', 590, 5000);
  insert into public.guest_pass_offers (workspace_id, name, unit, price_cents) values (s, 'Day guest', 'day', 1500);
  insert into public.session_settings (workspace_id, generate_weeks_ahead) values (s, 9) on conflict (workspace_id) do update set generate_weeks_ahead = 9;
  insert into public.levels (workspace_id, name) values (s, 'Ground') returning id into v_level;
  insert into public.offices (workspace_id, level_id, name, x, y, w, h) values (s, v_level, 'Studio A', 0, 0, 4, 4) returning id into v_office;
  insert into public.desks (workspace_id, office_id, name, x, y, w, h) values (s, v_office, 'Table 1', 0, 0, 2, 2) returning id into v_desk;
  insert into public.seats (workspace_id, desk_id, name, x, y) values (s, v_desk, 'Seat 1', 0, 0) returning id into v_seat;
  insert into public.session_rooms (workspace_id, name, capacity) values (s, 'Practice room', 6) returning id into v_room;
  insert into public.session_practitioners (workspace_id, display_name) values (s, 'Philippa Marchbank') returning id into v_teacher;
  insert into public.session_entitlement_products (workspace_id, kind, name, sessions, validity_days, price_minor, currency) values (s, 'session_pass', 'Ten visits', 10, 180, 15000, 'EUR') returning id into v_pass;
  insert into public.price_rule_lines (workspace_id, office_id, unit, from_units, to_units, price_minor, currency) values (s, v_office, 'hour', 1, 3, 2000, 'EUR'), (s, v_office, 'hour', 4, null, 1500, 'EUR');
  insert into public.price_rule_lines (workspace_id, session_room_id, unit, price_minor, currency) values (s, v_room, 'hour', 1200, 'EUR');
  insert into public.price_rule_lines (workspace_id, session_room_id, practitioner_id, unit, price_minor, currency) values (s, v_room, v_teacher, 'hour', 777, 'EUR');
  insert into public.price_rule_fallbacks (workspace_id, desk_id) values (s, v_desk);
  insert into public.space_rental_fees (workspace_id, office_id, unit, fee_cents) values (s, v_office, 'day', 9000);
end $$;

-- ── saved ──
select pg_temp.act_as('00000000-0000-4000-8000-000000001654');
do $$ begin perform set_config('deskilo.lists.tpl', public.save_workspace_as_template(pg_temp.id('from'), 'lists_shop', 'A shop and a house', 'Lists', 'private', '{}', null)::text, false);
end $$;
reset role;
select pg_temp.act_as('00000000-0000-4000-8000-000000001654');
do $$ begin perform set_config('deskilo.lists.file', public.export_workspace_configuration(pg_temp.id('from'))::text, false); end $$;
select ok(current_setting('deskilo.lists.file') !~ 'Marchbank|Castagnou|"price_minor": 777[^0-9]|OwnOfTheFirst', 'a file holds no teacher, no price agreed for one, no owner and no link to a group');
select ok(not (current_setting('deskilo.lists.file')::jsonb->'workspace' ? 'whatsapp_group'), 'the link to the group is not in it at all');
reset role;
select ok((select configuration::text !~ 'Marchbank|Castagnou|"price_minor": 777[^0-9]' from public.workspace_templates where key = 'lists_shop'), 'nor does the saved configuration');

-- ── started again ──
create or replace function pg_temp.apply_to(p text, p_user uuid) returns void language plpgsql as $$
begin
  perform pg_temp.act_as(p_user);
  perform set_config('deskilo.lists.result', public.apply_workspace_template(pg_temp.id(p), (select id from public.workspace_templates where key = 'lists_shop'), null)::text, false);
  reset role;
end $$;
update public.workspace_templates set visibility = 'public' where key = 'lists_shop';
do $$ begin perform pg_temp.apply_to('same', '00000000-0000-4000-8000-000000001655'); end $$;
select is(current_setting('deskilo.lists.result')::jsonb->'refused', '[]'::jsonb, 'in a business of the same country nothing is refused');
select is(pg_temp.list('same', t), pg_temp.list('from', t), t || ' is the same there')
  from unnest(array['unit_conversions', 'item_groups', 'item_units', 'item_dimensions', 'item_dimension_values', 'item_variants', 'expense_categories', 'customer_groups',
    'payment_term_profiles', 'charge_codes', 'guest_pass_offers', 'price_rule_lines', 'price_rule_fallbacks', 'space_rental_fees']) t;
select isnt(pg_temp.list('from', 'price_rule_lines'), '[]'::jsonb, 'and there were prices to compare');
select is((select generate_weeks_ahead from public.session_settings where workspace_id = pg_temp.id('same')), 9, 'the timetable is made as far ahead');
select is((select g.name || '<' || p.name from public.services s join public.item_groups g on g.id = s.group_id join public.item_groups p on p.id = g.parent_id
            where s.workspace_id = pg_temp.id('same') and s.name = 'House lager'), 'Beer<Drinks', 'the goods stand in their group, and the group in its own');
select is((select string_agg(v.label, '+' order by v.label) from public.item_variants x join public.item_variant_values y on y.variant_id = x.id join public.item_dimension_values v on v.id = y.value_id
            where x.workspace_id = pg_temp.id('same')), 'Big+Red', 'a variant is told by the values of there');
select is((select whatsapp_group from public.workspaces where id = pg_temp.id('same')), 'https://chat.whatsapp.com/OwnOfTheSecond', 'the link of the other business is its own');

-- ── applied twice changes nothing ──
do $$ begin perform set_config('deskilo.lists.before', pg_temp.standing('same'), false); perform pg_temp.apply_to('same', '00000000-0000-4000-8000-000000001655'); end $$;
select is(pg_temp.standing('same'), current_setting('deskilo.lists.before'), 'applied twice changes nothing');

-- ── another currency and another country ──
do $$ begin perform pg_temp.apply_to('abroad', '00000000-0000-4000-8000-000000001656'); end $$;
select ok(pg_temp.named(current_setting('deskilo.lists.result')::jsonb, 'currency') like '%charge_codes:SHIP%' and pg_temp.named(current_setting('deskilo.lists.result')::jsonb, 'currency') like '%space_rental:Ground/Studio A%',
  'an amount of another currency is named, with the place it was for');
select is((select count(*)::int from public.price_rule_lines where workspace_id = pg_temp.id('abroad')), 0, 'no price of another currency arrives');
select is((select active::text || amount_minor::text from public.charge_codes where workspace_id = pg_temp.id('abroad') and code = 'SHIP'), null, 'a charge without its amount');
select is((select active from public.charge_codes where workspace_id = pg_temp.id('abroad') and code = 'SHIP'), false, 'is switched off');
select is((select vat_rate_percent from public.expense_categories where workspace_id = pg_temp.id('abroad') and code = 'glassware'), null, 'a tax rate stays in its country');
select ok(pg_temp.named(current_setting('deskilo.lists.result')::jsonb, 'country') like '%expense_categories:Glassware%', 'and is named');

-- ── a file, looked at before it is taken in ──
create or replace function pg_temp.look(p_config jsonb) returns jsonb language plpgsql as $$
declare v jsonb;
begin
  perform pg_temp.act_as('00000000-0000-4000-8000-000000001655');
  v := public.preview_workspace_configuration(pg_temp.id('same'), p_config, 'merge');
  reset role;
  return v;
end $$;
do $$ begin perform set_config('deskilo.lists.look', pg_temp.look('{"workspace": {"whatsapp_group": "https://chat.whatsapp.com/Foreign"}, "tables": {
  "customer_groups": [{"row_key": "r00000000000000000000000000000001", "code": "NEW", "name": "New"}, {"row_key": "r00000000000000000000000000000002", "code": "new", "name": "Newer"},
                      {"row_key": "r00000000000000000000000000000003", "code": "TRADE", "name": "Otherwise"}],
  "price_rule_fallbacks": [{"row_key": "r00000000000000000000000000000004", "place": "O:Nowhere/Room"}]}}')::text, false); end $$;
select is((select string_agg((i->>'key') || ':' || (i->>'op') || ':' || coalesce(i->>'reason', ''), ',' order by n) from jsonb_array_elements(current_setting('deskilo.lists.look')::jsonb->'entities') e,
             jsonb_array_elements(e->'items') with ordinality x(i, n) where e->>'key' = 'customer_groups'), 'NEW:add:,new:change:clash,TRADE:change:clash', 'the second of a name is told as a clash, and so is a row the business has itself');
select is(pg_temp.named(current_setting('deskilo.lists.look')::jsonb, 'clash'), 'customer_groups:TRADE,customer_groups:new', 'the import says the same');
select is(pg_temp.named(current_setting('deskilo.lists.look')::jsonb, 'unlinked'), 'price_rules:Nowhere/Room', 'a price for a place that is not here is named');
select is(pg_temp.standing('same'), current_setting('deskilo.lists.before'), 'looking changed nothing');

-- ── a business that is created from the configuration ──
select pg_temp.act_as('00000000-0000-4000-8000-000000001656');
do $$ begin perform set_config('deskilo.lists.born', public.create_workspace_once('00000000-0000-4000-8000-000000146501', 'Shop Four', 'GB', 'GBP', 'Europe/London', 'dev', false, null,
  (select id from public.workspace_templates where key = 'lists_shop'))::text, false); end $$;
select cmp_ok((select jsonb_array_length(coalesce(a.result->'refused', '[]')) from public.workspace_template_applications a where a.workspace_id = pg_temp.id('born')),
  '>', 0, 'who creates a business from a configuration can read what stayed out');
reset role;
select pg_temp.act_as('00000000-0000-4000-8000-000000001655');
select is((select count(*)::int from public.workspace_template_applications a where a.workspace_id = pg_temp.id('born')), 0, 'and nobody of another business can');
reset role;

-- ── from test to real ──
update public.workspaces set feature_flags = feature_flags || '{"environmentPairs": true, "deployments": true}' where id = pg_temp.id('from');
select pg_temp.act_as('00000000-0000-4000-8000-000000001654');
do $$ begin perform set_config('deskilo.lists.twin', public.create_workspace_twin(pg_temp.id('from'))::text, false); end $$;
reset role;
update public.workspaces set feature_flags = feature_flags || '{"environmentPairs": true, "deployments": true}' where id = pg_temp.id('twin');
create or replace function pg_temp.parts() returns text[] language sql as $$ select array['vat', 'floor_plan', 'class_rooms', 'services', 'passes', 'price_rules', 'space_rental', 'customer_groups', 'session_settings'] $$;
grant execute on function pg_temp.parts() to authenticated;
create or replace function pg_temp.way(p_do text) returns jsonb language plpgsql as $$
declare v jsonb; a uuid := pg_temp.id('from'); b uuid := pg_temp.id('twin');
begin
  perform pg_temp.act_as('00000000-0000-4000-8000-000000001654');
  if p_do = 'look' then v := public.preview_deployment(a, b, pg_temp.parts()); else v := public.deploy_entities(a, b, pg_temp.parts()); end if;
  reset role; return v;
end $$;
do $$ begin insert into public.customer_groups (workspace_id, code, name) values (pg_temp.id('from'), 'LATER', 'Later'); perform set_config('deskilo.lists.look', pg_temp.way('look')::text, false); end $$;
select is((select string_agg((i->>'op') || ' ' || (i->>'key'), ',') from jsonb_array_elements(current_setting('deskilo.lists.look')::jsonb->'entities') e, jsonb_array_elements(e->'items') i where e->>'key' = 'customer_groups'),
  'add LATER', 'the preview of a deployment names each row');
select is((select count(*)::int from jsonb_array_elements(current_setting('deskilo.lists.look')::jsonb->'entities') e, jsonb_array_elements(e->'items') i where e->>'key' = 'price_rules' and i ? 'reason'),
  0, 'and does not say that a price lacks its place when the place comes along');
do $$ begin perform set_config('deskilo.lists.result', pg_temp.way('deploy')::text, false); end $$;
select is(current_setting('deskilo.lists.result')::jsonb->'refused', '[]'::jsonb, 'a deployment says what stayed out: nothing');
select is(pg_temp.list('twin', 'price_rule_lines') || pg_temp.list('twin', 'space_rental_fees'), pg_temp.list('from', 'price_rule_lines') || pg_temp.list('from', 'space_rental_fees'),
  'the prices of the places stand there once the plan does');
do $$ begin
  update public.price_rule_lines set active = false where workspace_id = pg_temp.id('from') and to_units = 3;
  update public.price_rule_lines set from_units = 2 where workspace_id = pg_temp.id('from') and from_units = 4;
  perform set_config('deskilo.lists.result', pg_temp.way('deploy')::text, false); end $$;
select is(current_setting('deskilo.lists.result')::jsonb->'refused', '[]'::jsonb, 'a band that moves over another one is no clash');
select is(pg_temp.list('twin', 'price_rule_lines') @> pg_temp.list('from', 'price_rule_lines')
      and (select count(*) from public.price_rule_lines where workspace_id = pg_temp.id('twin') and active) = jsonb_array_length(pg_temp.list('from', 'price_rule_lines')), true, 'and the other side has the same bands');

-- ── no text names a person, in the older parts either ──
create or replace function pg_temp.save_says() returns text language plpgsql as $$
declare v_detail text;
begin
  perform pg_temp.act_as('00000000-0000-4000-8000-000000001654');
  perform public.save_workspace_as_template(pg_temp.id('from'), 'lists_shop', 'A shop and a house', 'Lists', 'private', '{}', null);
  reset role; return 'saved';
exception when others then get stacked diagnostics v_detail = pg_exception_detail; reset role; return v_detail::jsonb->>'field' || ':' || (sqlerrm ~ 'Marchbank')::text;
end $$;
do $$ begin update public.offices set name = 'Philippa Marchbank' where workspace_id = pg_temp.id('from'); end $$;
select is(pg_temp.save_says(), 'price_rule_lines.place:false', 'the name of a place that names a teacher is refused, without the name');
do $$ begin update public.offices set name = 'Studio A' where workspace_id = pg_temp.id('from'); update public.levels set name = 'Call 0033 612 345 678' where workspace_id = pg_temp.id('from');
  delete from public.price_rule_lines where workspace_id = pg_temp.id('from'); delete from public.price_rule_fallbacks where workspace_id = pg_temp.id('from'); delete from public.space_rental_fees where workspace_id = pg_temp.id('from'); end $$;
select is(pg_temp.save_says(), 'floor_plan.name:false', 'a floor that holds a telephone number is refused');
do $$ begin update public.levels set name = 'Ground' where workspace_id = pg_temp.id('from'); insert into public.closure_days (workspace_id, day, reason) values (pg_temp.id('from'), public.workspace_today(pg_temp.id('from')) + 30, 'Ask lists-4@deskilo.test'); end $$;
select is(pg_temp.save_says(), 'closure_days.reason:false', 'so is the text of a closing day');
select * from finish();
rollback;
