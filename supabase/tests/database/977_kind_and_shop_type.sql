-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The type of shop goes with the kind, in one request: stored without configurableSettings, refused whole when it is not a
-- type, written once however often the request is sent, and not needed by an app that does not know it. A new shop starts as
-- "other". Rolled back.
begin;
select plan(25);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00009771' || lpad(n::text, 4, '0'))::uuid;
$$;
create function pg_temp.become(n int) returns void language sql as $$
  select set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')::text, true);
$$;
-- one request of the owner: its number, the features, and the further arguments of the call, if any
create function pg_temp.apply(p_ws uuid, p_request int, p_flags jsonb, p_type text) returns jsonb language sql as $$
  select public.apply_business_kind_v1(p_ws, pg_temp.u(p_request), 'shop', '', k.profile_version, k.profile_digest, p_flags, null, p_type)
    from public.business_kinds k where k.code = 'shop';
$$;
create function pg_temp.type_of(p_ws uuid) returns text language sql as $$
  select public.setting_value(p_ws, 'business.shop_type') #>> '{}';
$$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'shop-type-' || n || '@example.test', '', now(), now(), now()
  from generate_series(1, 2) n;
do $$ begin perform pg_temp.become(1); end $$;
create temp table shop as select public.create_workspace_once(pg_temp.u(900), 'Shop', 'FR', 'EUR', 'Europe/Paris') as id;

-- ── the types ──
select is((select choices from public.setting_definitions where key = 'business.shop_type'),
  '["grocery","bakery","butcher","florist","corner_shop","wholesale","other"]'::jsonb, 'the types of shop, wholesale and other among them');
select is(pg_temp.type_of((select id from shop)), 'other', 'a new shop starts as another shop');
select is(public.feature_effective((select id from shop), 'configurableSettings'), false, 'the business does not edit its settings itself');
select throws_like(format('select public.set_setting(%L, ''business.shop_type'', ''"bakery"''::jsonb, '''')', (select id from shop)),
  '%configurable settings are switched off%', 'the setting alone is refused there, as before');

-- ── a type nobody offers ──
select throws_ok(format('select pg_temp.apply(%L, 101, ''{"stockManagement": true}''::jsonb, ''casino'')', (select id from shop)),
  'DKX11', null, 'an unknown type refuses the request');
select is(public.setting_value((select id from shop), 'business.kind') #>> '{}', 'coworking', '... the kind with it');
select is(public.feature_effective((select id from shop), 'stockManagement'), false, '... the features with it');
select is(pg_temp.type_of((select id from shop)), 'other', '... and the type stays');
select is((select count(*)::int from public.configuration_choice_events where request_id = pg_temp.u(101)), 0, '... and nothing is recorded for it');

-- ── kind, type and features in one write ──
create temp table first_answer as select pg_temp.apply((select id from shop), 102, '{"stockManagement": true}', 'bakery') as a;
select is((select a ->> 'kind_stage' from first_answer), 'applied', 'the request is applied');
select is(pg_temp.type_of((select id from shop)), 'bakery', 'the type is stored although the business does not edit its settings');
select ok(public.feature_effective((select id from shop), 'stockManagement'), 'the features came on with it');
select is((select changed -> 'business.shop_type' ->> 'after' from public.configuration_choice_events
            where request_id = pg_temp.u(102) and stage = 'kind'), 'bakery', 'the record of the choice names the type');

-- ── the same request again ──
select is((pg_temp.apply((select id from shop), 102, '{"stockManagement": true}', 'florist') ->> 'replayed')::boolean, true, 'the same request answers what it recorded');
select is(pg_temp.type_of((select id from shop)), 'bakery', '... and writes nothing again');
select is((select count(*)::int from public.setting_values where workspace_id = (select id from shop) and key = 'business.shop_type'), 1, 'the type was stored once');

-- ── the features moved meanwhile: the type goes back with the kind ──
select is((select public.apply_business_kind_v1((select id from shop), pg_temp.u(103), 'shop', '', k.profile_version, k.profile_digest,
    '{"stockLots": true}'::jsonb, '{"stockManagement": false}'::jsonb, 'florist') ->> 'refusal'
    from public.business_kinds k where k.code = 'shop'), 'flags_moved', 'a request planned on other features is refused');
select is(pg_temp.type_of((select id from shop)), 'bakery', '... and leaves the type as it was');

-- ── the call of an app that does not know the type ──
select lives_ok(format('select public.apply_business_kind_v1(p_workspace => %L, p_request_id => %L, p_kind => ''shop'', p_more_kinds => ''studio'',
    p_reviewed_version => k.profile_version, p_reviewed_digest => k.profile_digest, p_flags => ''{}''::jsonb, p_expected => null)
    from public.business_kinds k where k.code = ''shop''', (select id from shop), pg_temp.u(104)), 'the call without a type goes on');
select is(pg_temp.type_of((select id from shop)), 'bakery', '... and leaves the type as it was');

-- ── somebody without the right ──
do $$ begin perform pg_temp.become(2); end $$;
select throws_like(format('select pg_temp.apply(%L, 105, ''{}''::jsonb, ''florist'')', (select id from shop)), '%not allowed%', 'somebody else is refused');
do $$ begin perform pg_temp.become(1); end $$;
select is(pg_temp.type_of((select id from shop)), 'bakery', '... and the type stays');

-- ── a shop that was there before ──
-- the statement of the migration, word for word, on one shop that never stored a type, one that did and one that is no shop
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by)
select pg_temp.u(10 + n), 'Before ' || n, 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1) from generate_series(1, 3) n;
do $$ begin
  perform set_config('request.jwt.claims', '', true); -- a migration runs for nobody
  perform public.store_setting(pg_temp.u(11), 'business.kind', '"shop"', '', null);
  perform public.store_setting(pg_temp.u(12), 'business.more_kinds', '"studio,shop"', '', null);
  perform public.store_setting(pg_temp.u(12), 'business.shop_type', '"florist"', '', null);
end $$;
do $$
declare w record;
begin
  for w in
    select ws.id from public.workspaces ws
     where (public.setting_value(ws.id, 'business.kind') #>> '{}' = 'shop'
            or 'shop' = any (string_to_array(coalesce(public.setting_value(ws.id, 'business.more_kinds') #>> '{}', ''), ',')))
       and not exists (select 1 from public.setting_values s
                        where s.workspace_id = ws.id and s.key = 'business.shop_type' and s.valid_to is null)
  loop
    perform public.store_setting(w.id, 'business.shop_type', '"grocery"'::jsonb, 'the type shown before a shop starts as "other"', null);
  end loop;
end $$;
select is(pg_temp.type_of(pg_temp.u(11)), 'grocery', 'a shop without a stored type stays the grocery it was shown as');
select is(pg_temp.type_of(pg_temp.u(12)), 'florist', 'a stored type stays');
select is(pg_temp.type_of(pg_temp.u(13)), 'other', 'a business that is no shop gets nothing stored');

select * from finish();
rollback;
