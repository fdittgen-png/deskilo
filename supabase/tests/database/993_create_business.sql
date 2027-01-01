-- SPDX-License-Identifier: AGPL-3.0-or-later
-- One request creates a business with all its answers: the business and its twin carry the kind, its functions, the
-- answers, the place in VAT and the default rate. Whatever is refused leaves nothing behind, and the same request again
-- answers with the same business and writes nothing. A business is made from one's own template: what its owner says now
-- wins over what the template brought, and what was copied keeps a rate that is in use. Rolled back.
begin;
select plan(55);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00009931' || lpad(n::text, 4, '0'))::uuid;
$$;
-- what is asked of the kind [p_code], its profile as it is now
create function pg_temp.kind(p_code text) returns jsonb language sql stable as $$
  select jsonb_build_object('kind', k.code, 'more_kinds', '', 'shop_type', case when k.code = 'shop' then 'bakery' end,
    'profile_version', k.profile_version, 'profile_digest', k.profile_digest, 'flags', k.feature_profile)
    from public.business_kinds k where k.code = p_code
$$;
-- registered for VAT with [p_defaults] of two rates marked as the default
create function pg_temp.tax(p_defaults int default 1) returns jsonb language sql immutable as $$
  select jsonb_build_object('regime', 'vat_registered', 'rates', jsonb_build_array(
    jsonb_build_object('label', 'Standard', 'percent', 20, 'category', 'S', 'is_default', p_defaults > 0),
    jsonb_build_object('label', 'Reduced', 'percent', 10, 'category', 'S', 'is_default', p_defaults > 1)))
$$;
-- person [p_who] (null: nobody) sends request [p_request]: the answer, or the code and the detail it was refused with
create function pg_temp.creates(p_who int, p_request int, p_kind jsonb, p_tax jsonb default null, p_country text default 'FR',
  p_twin boolean default true, p_setup jsonb default '{"answers": {"sells_goods": false, "vat_registered": true}, "levels": {"money": "basic"}, "answer_sources": {"sells_goods": "kind", "vat_registered": "owner"}, "level_sources": {"money": "kind"}, "undecided": ["sells_goods"], "catalogue_version": 1}',
  p_template uuid default null)
returns jsonb language plpgsql as $f$
declare v jsonb; d text;
begin
  perform set_config('request.jwt.claims', case when p_who is null then '{"role": "authenticated"}'
    else jsonb_build_object('sub', pg_temp.u(p_who), 'role', 'authenticated', 'aal', 'aal2')::text end, true);
  set local role authenticated;
  begin
    v := public.create_business_v1(pg_temp.u(p_request), 'One request', p_country, 'EUR', 'Europe/Paris', 'prod', p_twin, p_template,
      '{"moneyTab": true}'::jsonb, p_kind, p_setup, p_tax);
  exception when others then
    get stacked diagnostics d = pg_exception_detail;
    v := jsonb_build_object('refused', sqlstate, 'detail', coalesce(d, ''), 'said', sqlerrm);
  end;
  reset role;
  perform set_config('request.jwt.claims', '', true);
  return v;
end
$f$;
-- what person [p_who] has: businesses, memberships, requests
create function pg_temp.has(p_who int) returns text language sql as $$
  select concat_ws(' ', (select count(*) from public.workspaces w where w.created_by = pg_temp.u(p_who)),
    (select count(*) from public.members m where m.user_id = pg_temp.u(p_who)),
    (select count(*) from public.workspace_creation_requests r where r.created_by = pg_temp.u(p_who)))
$$;
create temp table made (name text primary key, answer jsonb);
grant execute on all functions in schema pg_temp to authenticated;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'one-request-' || n || '@example.test', '', now(), now(), now()
  from generate_series(1, 5) n;

-- ── the business and its twin ──
insert into made values ('service', pg_temp.creates(1, 11, pg_temp.kind('service'), pg_temp.tax()));
create temp view pair as select w.* from public.workspaces s join public.workspaces w on w.pair_id = s.pair_id
 where s.id = (select (answer ->> 'workspace_id')::uuid from made where name = 'service');
select is((select answer - 'workspace_id' from made where name = 'service'), '{"replayed": false, "left_off": []}'::jsonb, 'the business is made, nothing left off');
select is((select count(*)::int from pair), 2, 'it has a twin');
select is((select string_agg(distinct public.setting_value(id, 'business.kind') #>> '{}', ',') from pair), 'service', 'both are of the kind that was chosen');
select is((select count(*)::int from pair p, public.business_kinds k, jsonb_each(k.feature_profile) f
            where k.code = 'service' and public.feature_raw(p.feature_flags, f.key) is distinct from (f.value)::boolean), 0, 'both have the functions of the kind');
select is((select count(*)::int from pair p join public.workspace_setup_journeys j on j.workspace_id = p.id
            where j.answers = '{"sells_goods": false, "vat_registered": true}' and j.levels = '{"money": "basic"}'
              and j.answer_sources ->> 'vat_registered' = 'owner' and j.undecided_answers = array['sells_goods'] and j.catalogue_version = 1), 2, 'both keep the answers and where they came from');
select is((select count(*)::int from pair where vat_regime = 'vat_registered' and vat_regime_confirmed_at is not null), 2, 'both are registered for VAT, confirmed');
select is((select string_agg(r.percent::int || ' ' || r.label, ',') from pair p join public.vat_rates r on r.id = public.workspace_default_vat_rate_id(p.id)), '20 Standard,20 Standard', 'both have the default rate');
select is((select string_agg(b.from_pct || '-' || b.to_pct || ' ' || b.fee_cents, ',') from pair p join public.fee_bands b on b.workspace_id = p.id), '0-100 0,0-100 0', 'without places there is one fee, nothing yet');

-- ── the same request again ──
create temp table before as select (select jsonb_agg(to_jsonb(p) order by p.id) from pair p) as w,
  (select jsonb_agg(to_jsonb(r) order by r.id) from pair p join public.vat_rates r on r.workspace_id = p.id) as r,
  (select count(*) from public.configuration_choice_events e join pair p on p.id = e.workspace_id) as e;
insert into made values ('again', pg_temp.creates(1, 11, pg_temp.kind('shop'), pg_temp.tax()));
select is((select answer from made where name = 'again'), (select answer || '{"replayed": true}' from made where name = 'service'), 'the same request answers with the same business');
select is(pg_temp.has(1), '2 2 1', 'and there is one business with its twin');
select is((select jsonb_agg(to_jsonb(p) order by p.id) from pair p), (select w from before), 'neither business was written again');
select is((select jsonb_agg(to_jsonb(r) order by r.id) from pair p join public.vat_rates r on r.workspace_id = p.id), (select r from before), 'nor their rates');
select is((select count(*) from public.configuration_choice_events c join pair p on p.id = c.workspace_id), (select b.e from before b), 'nor what was chosen');

-- ── the request id of another person is their own ──
insert into made values ('other', pg_temp.creates(2, 11, pg_temp.kind('coworking'), '{"regime": "exempt"}', 'FR', false, null));
select is((select (answer ->> 'replayed')::boolean from made where name = 'other'), false, 'another person with the same request id makes a business of their own');
select isnt((select answer ->> 'workspace_id' from made where name = 'other'), (select answer ->> 'workspace_id' from made where name = 'service'), 'and is not told of the first one');
create temp view theirs as select w.* from public.workspaces w where w.created_by = pg_temp.u(2);
select is((select string_agg(vat_regime || ' ' || (vat_regime_confirmed_at is not null), ',') from theirs), 'exempt true', 'a small business without VAT is an answer too, confirmed');
select is((select count(*)::int from theirs t join public.vat_rates r on r.workspace_id = t.id), 0, 'and brings no rate');
select is((select count(*)::int from theirs t join public.fee_bands b on b.workspace_id = t.id), 3, 'with places the shares stay');
select is((select count(*)::int from theirs t join public.workspace_setup_journeys j on j.workspace_id = t.id), 0, 'no answers sent, none stored');

insert into made values ('club', pg_temp.creates(5, 51, pg_temp.kind('association'), '{"regime": "not_subject"}', 'FR', false, null));
select is((select vat_regime || ' ' || (vat_regime_confirmed_at is not null) from public.workspaces where created_by = pg_temp.u(5)), 'not_subject true', 'and so is an association outside VAT');

-- ── a refusal leaves nothing behind ──
select is(pg_temp.creates(3, 31, pg_temp.kind('service') || '{"profile_digest": "older"}') ->> 'refused', 'DKX11', 'a profile that changed since it was read is refused');
select is((pg_temp.creates(3, 31, pg_temp.kind('service') || '{"profile_version": 999}') ->> 'detail')::jsonb, '{"problem": "profile_changed"}'::jsonb, 'and says so');
select is(pg_temp.creates(3, 32, pg_temp.kind('service') || '{"kind": "observatory"}') ->> 'refused', 'DKX11', 'an unknown kind is refused');
select isnt(pg_temp.creates(3, 33, pg_temp.kind('service'), pg_temp.tax(2)) ->> 'refused', null, 'two default rates are refused');
select isnt(pg_temp.creates(3, 34, jsonb_set(pg_temp.kind('service'), '{flags,moneyTab}', '"perhaps"')) ->> 'refused', null, 'a function that is neither on nor off is refused');
select is(pg_temp.creates(3, 35, pg_temp.kind('service'), '{"regime": "perhaps"}') ->> 'refused', 'DKN02', 'a place in VAT nobody knows is refused');
select is(pg_temp.has(3), '0 0 0', 'after six refusals there is no business, no member and no request');
select is(pg_temp.creates(3, 31, pg_temp.kind('service')) ->> 'replayed', 'false', 'the refused request can be sent again');
select is(pg_temp.creates(null, 41, pg_temp.kind('service')) ->> 'refused', 'DKN01', 'nobody signed in is refused');

-- ── a country without a till ──
insert into made values ('shop', pg_temp.creates(4, 42, pg_temp.kind('shop'), null, 'PT', false));
select is((select answer -> 'left_off' from made where name = 'shop'), '["counterReceipts", "counterTillSessions"]'::jsonb, 'in Portugal the answer names the till as left off');
select is(pg_temp.creates(4, 42, pg_temp.kind('shop'), null, 'PT', false) -> 'left_off', '["counterReceipts", "counterTillSessions"]'::jsonb, 'and again when the request is sent again');
select is((select string_agg(concat_ws(' ', public.feature_raw(w.feature_flags, 'counterReceipts'), w.vat_regime_confirmed_at is null, public.setting_value(w.id, 'business.shop_type') #>> '{}'), ',')
             from public.workspaces w where w.created_by = pg_temp.u(4)), 'f t bakery', 'the till is off, the type of shop is kept, VAT was not asked');

-- ── from one's own template ──
-- What the app sends: an answer to every question and a level for every process, whoever said it. [p_owner] are the answers of
-- the person, every other one is the kind's; the app knows no source for a question it does not ask of the kind.
create function pg_temp.said(p_owner jsonb, p_levels jsonb default '{}', p_undecided jsonb default '[]') returns jsonb language sql immutable as $$
  select jsonb_build_object('answers', a.v || p_owner,
      'levels', '{"bookings": "none", "community": "basic", "money": "invoices", "payments": "online", "tax": "vat", "purchases": "full", "presentation": "public", "operations": "basic", "assistant": "off"}'::jsonb || p_levels,
      'answer_sources', (select jsonb_object_agg(k, case when p_owner ? k then 'owner' else 'kind' end) from jsonb_object_keys(a.v || p_owner) k
                          where p_owner ? k or k not in ('books_places', 'several_rooms_or_sites', 'approve_bookings', 'door_tablet', 'members_owe_money', 'sells_at_counter', 'association', 'keeps_client_records')),
      'level_sources', '{"bookings": "recommendation", "community": "recommendation", "money": "recommendation", "payments": "recommendation", "tax": "recommendation", "purchases": "recommendation", "presentation": "recommendation", "operations": "recommendation", "assistant": "recommendation"}'::jsonb,
      'undecided', p_undecided, 'catalogue_version', 3)
    from (select '{"books_places": false, "several_rooms_or_sites": false, "gives_sessions": false, "approve_bookings": false, "door_tablet": false, "issue_invoices": true, "members_owe_money": false, "sells_at_counter": false, "makes_quotes": true, "takes_orders": false, "runs_projects": true, "pay_online": true, "vat_registered": true, "tracks_purchases": true, "keeps_stock": false, "keep_books": false, "several_sites": false, "public_page": true, "association": false, "organised": false, "keeps_client_records": false, "employs_people": false}'::jsonb as v) a
$$;
-- the usual rates of France as the app sends them
create function pg_temp.usual() returns jsonb language sql immutable as $$
  select jsonb_build_object('regime', 'vat_registered', 'rates', jsonb_agg(jsonb_build_object('label', l, 'percent', p, 'category', 'S', 'is_default', p = 20,
      'group_key', g, 'outside_base', false, 'exemption_reason', '', 'active', true, 'valid_from', '1900-01-01', 'valid_to', null, 'supersedes_id', '') order by p desc))
    from (values ('Standard 20 %', 20, 'standard'), ('Intermédiaire 10 %', 10, 'intermediate'), ('Réduit 5,5 %', 5.5, 'reduced'), ('Particulier 2,1 %', 2.1, 'super_reduced')) v(l, p, g)
$$;
-- the business [p_name] and its test business
create function pg_temp.pair_of(p_name text) returns setof uuid language sql stable as $$
  select w.id from public.workspaces s join public.workspaces w on w.id = s.id or w.pair_id = s.pair_id
   where s.id = (select (m.answer ->> 'workspace_id')::uuid from made m where m.name = p_name)
$$;
-- the rates of [p_name] and its test business, from the highest on: off when not in use, * the default
create function pg_temp.rates_of(p_name text) returns text language sql stable as $$
  select string_agg(l, ' | ' order by l) from (
    select string_agg(r.label || case when r.active then '' else ' off' end || case when r.is_default then '*' else '' end, ', ' order by r.percent desc, r.label) as l
      from public.vat_rates r where r.workspace_id in (select pg_temp.pair_of(p_name)) group by r.workspace_id) x
$$;
-- what of [p_name] is taxed: the rate each thing holds, off when that rate is not in use
create function pg_temp.taxed(p_name text) returns text language sql stable as $$
  select string_agg(t.what || ' ' || coalesce(trim_scale(r.percent)::text || case when r.active then '' else ' off' end, 'none'), ', ' order by t.what)
    from (select 'accessory' as what, workspace_id, vat_rate_id from public.accessories union all select 'card', workspace_id, vat_rate_id from public.credit_products
          union all select 'package', workspace_id, vat_rate_id from public.packages union all select 'service', workspace_id, vat_rate_id from public.services) t
    left join public.vat_rates r on r.id = t.vat_rate_id
   where t.workspace_id in (select pg_temp.pair_of(p_name))
$$;
-- how the answers of [p_name] and its test business differ from what was expected: nothing when they do not
create function pg_temp.differs(p_name text, p_answers jsonb, p_levels jsonb, p_answer_sources jsonb, p_level_sources jsonb, p_undecided text[]) returns text language sql stable as $$
  select case when not exists (select 1 from pg_temp.pair_of(p_name)) then 'no business' else coalesce(string_agg(d.what || ': ' || d.found, '; '), '') end from pg_temp.pair_of(p_name) w
    left join public.workspace_setup_journeys j on j.workspace_id = w
    cross join lateral (values ('no answers', case when j.id is null then 'none' end),
      ('answers', case when j.answers <> p_answers then j.answers::text end), ('levels', case when j.levels <> p_levels then j.levels::text end),
      ('sources', case when j.answer_sources <> p_answer_sources then j.answer_sources::text end), ('level sources', case when j.level_sources <> p_level_sources then j.level_sources::text end),
      ('undecided', case when j.undecided_answers <> p_undecided then j.undecided_answers::text end)) d(what, found)
   where d.found is not null
$$;
-- person 1 saves the business [p_name] as a template with all its parts
create function pg_temp.saves(p_name text, p_key text) returns uuid language plpgsql as $$
declare v uuid := (select (m.answer ->> 'workspace_id')::uuid from made m where m.name = p_name);
begin
  update public.workspaces set feature_flags = feature_flags || '{"workspaceLibrary": true}' where id = v;
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(1), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  v := public.save_workspace_as_template(v, p_key, 'My ' || p_key);
  perform set_config('request.jwt.claims', '', true);
  return v;
end
$$;
create temp table saved (name text primary key, id uuid);
grant select on made, saved to authenticated;

-- the first business: its owner said no to a page for the public and yes to orders, and chose the level of the purchases. It was
-- made before the app asked who is employed and knew a level for the assistant.
insert into made values ('first', pg_temp.creates(1, 61, pg_temp.kind('service'), pg_temp.usual(), 'FR', false,
  (select jsonb_build_object('answers', s -> 'answers' #- '{employs_people}', 'levels', s -> 'levels' #- '{assistant}', 'answer_sources', s -> 'answer_sources' #- '{employs_people}',
                             'level_sources', s -> 'level_sources' #- '{assistant}', 'undecided', '[]'::jsonb, 'catalogue_version', 2)
     from pg_temp.said('{"public_page": false, "takes_orders": true, "vat_registered": true}', '{"purchases": "basic"}') s)));
select is((select answer ->> 'refused' from made where name = 'first'), null, 'a business is made from what the app sends');
insert into public.services (workspace_id, name, price_cents, vat_rate_id)
select r.workspace_id, 'Delivery', 1500, r.id from public.vat_rates r where r.workspace_id in (select pg_temp.pair_of('first')) and r.percent = 5.5;
insert into saved values ('services', pg_temp.saves('first', 'services'));
insert into public.packages (workspace_id, name, days, price_cents, vat_rate_id)
select r.workspace_id, 'Five days', 5, 10000, r.id from public.vat_rates r where r.workspace_id in (select pg_temp.pair_of('first')) and r.percent = 5.5;
insert into public.credit_products (workspace_id, name, half_days, price_cents, vat_rate_id)
select r.workspace_id, 'Ten half days', 10, 10000, r.id from public.vat_rates r where r.workspace_id in (select pg_temp.pair_of('first')) and r.percent = 10;
insert into public.accessories (workspace_id, name, supplement_cents, vat_rate_id)
select r.workspace_id, 'Screen', 200, r.id from public.vat_rates r where r.workspace_id in (select pg_temp.pair_of('first')) and r.percent = 2.1;
insert into saved values ('all', pg_temp.saves('first', 'all'));

-- What the second ones are asked, and what then stands: the answers of the first one, over them what the person said this time,
-- and what the first one never answered as it was sent. An answer nobody has decided yet replaces none.
create temp table expected as
  select f.answers || '{"keep_books": true, "vat_registered": true, "employs_people": false}'::jsonb as answers,
         f.levels || '{"assistant": "off"}'::jsonb as levels,
         (select jsonb_object_agg(k, 'earlier') from jsonb_object_keys(f.answers) k) || '{"keep_books": "owner", "vat_registered": "owner", "employs_people": "kind"}'::jsonb as answer_sources,
         (select jsonb_object_agg(k, 'earlier') from jsonb_object_keys(f.levels) k) || '{"assistant": "recommendation"}'::jsonb as level_sources
    from public.workspace_setup_journeys f where f.workspace_id in (select pg_temp.pair_of('first'));

insert into made select 'second', pg_temp.creates(1, 62, pg_temp.kind('service'), pg_temp.usual(), 'FR', false,
  pg_temp.said('{"keep_books": true, "vat_registered": true, "takes_orders": false}', '{}', '["organised", "employs_people", "takes_orders"]'), id) from saved where name = 'all';
select is((select answer - 'workspace_id' - 'left_off' from made where name = 'second'), '{"replayed": false}'::jsonb, 'a second business is made from one''s own template');
select is((select pg_temp.differs('second', answers, levels, answer_sources, level_sources, array['employs_people']) from expected), '',
  'what its owner said now stands, the rest is what the template brought');
select is((select j.catalogue_version || ' ' || j.version from public.workspace_setup_journeys j where j.workspace_id in (select pg_temp.pair_of('second'))), '3 2',
  'saved on top of them, for the questions of today');
select is(pg_temp.rates_of('second'), 'Standard 20 %*, Intermédiaire 10 %, Réduit 5,5 %, Particulier 2,1 %', 'each rate stands once, one is the default');
select is(pg_temp.taxed('second'), 'accessory 2.1, card 10, package 5.5, service 5.5', 'and everything copied is taxed as in the first one');

insert into made select 'exempt', pg_temp.creates(1, 63, pg_temp.kind('service'), '{"regime": "exempt"}', 'FR', false,
  jsonb_set(pg_temp.said('{"keep_books": true}'), '{answers,vat_registered}', 'false'), id) from saved where name = 'all';
select is((select answer - 'workspace_id' - 'left_off' from made where name = 'exempt'), '{"replayed": false}'::jsonb, 'one without VAT is made from it too');
select is((select pg_temp.differs('exempt', answers || '{"vat_registered": false}', levels, answer_sources || '{"vat_registered": "kind"}', level_sources, '{}') from expected), '',
  'the place in VAT is the one that was sent, whoever said it');
select is((select vat_regime from public.workspaces where id in (select pg_temp.pair_of('exempt'))), 'exempt', 'and so is what the business is');

insert into made select 'pair', pg_temp.creates(1, 64, pg_temp.kind('service'), pg_temp.usual(), 'FR', true,
  pg_temp.said('{"keep_books": true, "vat_registered": true}', '{}', '["organised", "employs_people"]'), id) from saved where name = 'all';
select is((select answer - 'workspace_id' - 'left_off' from made where name = 'pair'), '{"replayed": false}'::jsonb, 'one with its test business is made from it');
select is((select count(*)::int from pg_temp.pair_of('pair')), 2, 'both are there');
select is((select pg_temp.differs('pair', answers, levels, answer_sources, level_sources, array['employs_people']) from expected), '', 'both have the same answers');
select is(pg_temp.rates_of('pair'), 'Standard 20 %*, Intermédiaire 10 %, Réduit 5,5 %, Particulier 2,1 % | Standard 20 %*, Intermédiaire 10 %, Réduit 5,5 %, Particulier 2,1 %', 'and each rate once');
select is(pg_temp.taxed('pair'), 'accessory 2.1, accessory 2.1, card 10, card 10, package 5.5, package 5.5, service 5.5, service 5.5', 'which what was copied holds');

insert into made select 'abroad', pg_temp.creates(1, 65, pg_temp.kind('service'), '{"regime": "exempt"}', 'DE', false,
  pg_temp.said('{"keep_books": true, "vat_registered": false}'), id) from saved where name = 'services';
select is((select answer - 'workspace_id' - 'left_off' from made where name = 'abroad'), '{"replayed": false}'::jsonb, 'in another country with the same currency one without VAT is made from it');
select is((select pg_temp.differs('abroad', answers || '{"vat_registered": false}', levels, answer_sources, level_sources, '{}') from expected), '', 'with the answers of the first one');

insert into made select 'silent', pg_temp.creates(1, 66, pg_temp.kind('service'), null, 'FR', false, null, id) from saved where name = 'all';
select is((select pg_temp.differs('silent', f.answers, f.levels, (select jsonb_object_agg(k, 'earlier') from jsonb_object_keys(f.answers) k),
    (select jsonb_object_agg(k, 'earlier') from jsonb_object_keys(f.levels) k), '{}')
  from public.workspace_setup_journeys f where f.workspace_id in (select pg_temp.pair_of('first'))), '', 'without an answer sent, the template''s stand as they came');
select is(pg_temp.creates(1, 67, pg_temp.kind('service'), null, 'FR', false, '{"answers": ["no"], "levels": {}}', (select id from saved where name = 'all')) ->> 'detail', '{"field": "answers"}',
  'answers that are none are refused by their name');

-- ── rates of another name ──
update public.vat_rates r set label = case r.percent when 20 then 'TVA normale' when 10 then 'TVA hôtel' when 5.5 then 'TVA réduite' else 'TVA presse' end where r.workspace_id in (select pg_temp.pair_of('first'));
insert into saved values ('renamed', pg_temp.saves('first', 'renamed'));
insert into made select 'renamed', pg_temp.creates(1, 68, pg_temp.kind('service'), pg_temp.usual(), 'FR', false, pg_temp.said('{"vat_registered": true}'), id) from saved where name = 'renamed';
select is(pg_temp.taxed('renamed'), 'accessory 2.1, card 10, package 5.5, service 5.5', 'with rates of another name, everything copied keeps one that is in use');
select is(pg_temp.rates_of('renamed'), 'Standard 20 %*, TVA normale, Intermédiaire 10 %, TVA hôtel, Réduit 5,5 %, TVA réduite, Particulier 2,1 %, TVA presse', 'and the default is the one that was sent');
-- once the business stands, a rate that is not named is switched off, as always
do $$
declare v uuid := (select w from pg_temp.pair_of('renamed') w);
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(1), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  perform public.set_vat_rates(v, pg_temp.usual() -> 'rates');
  perform set_config('request.jwt.claims', '', true);
end
$$;
select is(pg_temp.rates_of('renamed'), 'Standard 20 %*, TVA normale off, Intermédiaire 10 %, TVA hôtel off, Réduit 5,5 %, TVA réduite off, Particulier 2,1 %, TVA presse off', 'later a rate that is not named is switched off');
select is(pg_temp.creates(1, 62, pg_temp.kind('service')) ->> 'replayed', 'true', 'the same request again answers with the same business');

-- ── the plans the app ships ──
select is((select bool_and((s.value ->> 'x')::int >= (d.value ->> 'x')::int
                       and (s.value ->> 'x')::int + case when s.value ->> 'orientation' in ('n', 's') then 6 else 4 end
                           <= (d.value ->> 'x')::int + (d.value ->> 'w')::int)
             from public.workspace_templates t, jsonb_array_elements(t.floor_plan) l, jsonb_array_elements(l.value -> 'offices') o,
                  jsonb_array_elements(o.value -> 'desks') d, jsonb_array_elements(d.value -> 'seats') s
            where t.owner_workspace_id is null), true, 'every seat of a plan the app ships stands on its desk');
select * from finish();
rollback;
