-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Every built-in configuration in every country the app offers: the business is made, and only what its country lacks is named. A
-- business that said its place in VAT and its language keeps both when a configuration is used in it, and the closing days of
-- another country stay out and are named. Rolled back.
begin;
select plan(28);

create function pg_temp.u(n int) returns uuid language sql immutable as $$ select ('00000000-0000-4000-8000-00015770' || lpad(n::text, 4, '0'))::uuid $$;
-- [p_sql] as the owner: what it answers, or the code of its refusal
create function pg_temp.as_owner(p_sql text) returns jsonb language plpgsql as $f$
declare v jsonb;
begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(1), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  execute 'set local role authenticated';
  begin execute p_sql into v;
  exception when others then v := to_jsonb('ERR ' || sqlstate || ' ' || sqlerrm); end;
  reset role;
  perform set_config('request.jwt.claims', '', true);
  return v;
end $f$;
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values (pg_temp.u(1), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'every-country@deskilo.test', '', now(), now(), now());

create temp table made (key text, country text, answer jsonb, ws uuid, left_out text, primary key (key, country));
-- a business in [p_country], made from the built-in [p_key] as the app sends it; the kind is the one the configuration is for
create function pg_temp.makes(p_key text, p_country text, p_name text default null) returns uuid language plpgsql as $f$
declare t public.workspace_templates; v jsonb; w uuid; v_name text := coalesce(p_name, p_key || ' ' || p_country);
begin
  select * into t from public.workspace_templates where key = p_key and owner_workspace_id is null;
  v := pg_temp.as_owner(format('select public.create_business_v1(gen_random_uuid(), %L, %L, %L, ''Europe/Paris'', ''dev'', false, %L, ''{}'', %L, null, %L)', v_name, p_country,
    case p_country when 'GB' then 'GBP' else 'EUR' end, t.id,
    (select jsonb_build_object('kind', b.code, 'more_kinds', '', 'profile_version', b.profile_version, 'profile_digest', b.profile_digest, 'flags', b.feature_profile)
       from public.business_kinds b where b.code = coalesce(t.kinds[1], 'coworking')),
    '{"regime": "vat_registered", "rates": [{"label": "Standard", "percent": 20, "category": "S", "is_default": true}]}'));
  w := v ->> 'workspace_id';
  insert into made select v_name, p_country, v, w, (select string_agg(concat_ws(' ', e->>'entity', e->>'code', e->>'target'), ', ' order by e->>'entity')
    from public.workspace_template_applications a, jsonb_array_elements(a.result->'refused') e where a.workspace_id = w and e->>'code' <> 'price');
  return w;
end $f$;

-- ── every configuration in every country ──
create temp table countries as select distinct t.country as code from public.tax_reference t where t.domain = 'country' and public.country_known(t.country, 'operating');
create temp table builtin as select key from public.workspace_templates where owner_workspace_id is null and visibility = 'builtin';
select cmp_ok((select count(*)::int from countries), '>=', 32, 'the countries the app offers');
select cmp_ok((select count(*)::int from builtin), '>=', 8, 'the built-in configurations');
do $$ begin
  perform public.store_setting(null, 'instance.max_businesses', '500', 'test', null);
  perform pg_temp.makes(b.key, c.code, b.key || ' ' || c.code) from builtin b, countries c;
end $$;
select is((select string_agg(key || ': ' || (answer #>> '{}'), E'\n' order by key) from made where ws is null), null, 'each of them makes a business in each country');
select is((select string_agg(distinct m.left_out, E'\n') from made m where m.country in ('FR', 'DE')), null, 'in France and in Germany everything arrives');
select is((select string_agg(distinct coalesce(m.left_out, 'nothing'), E'\n') from made m where m.country not in ('FR', 'DE', 'GB') and m.key not like 'tiny %' and m.left_out is distinct from 'closure_days holidays ' || m.country),
  null, 'elsewhere exactly the public holidays are named');
select is((select string_agg(m.key || ' ' || coalesce(m.left_out, 'nothing'), ', ' order by m.key) from made m where m.country = 'GB' and m.key not like 'ready%'),
  'association_fr GB closure_days holidays GB, credit_products currency GBP, tariffs currency GBP, tiny GB nothing', 'in pounds the French fees in euros stay out as well');
select is((select string_agg(distinct m.country, ',' order by m.country) from made m where exists (select 1 from public.closure_days d where d.workspace_id = m.ws)), 'DE,FR', 'no holiday of another country is there');
select is((select string_agg(m.key || ' ' || (select count(*) from public.closure_days d where d.workspace_id = m.ws), ', ' order by m.key) from made m
  where m.country in ('FR', 'DE') and m.key not like 'tiny%' and (select count(*) from public.closure_days d where d.workspace_id = m.ws) < 11), null, 'and both have those of their own, the German one from the French configuration too');
select is((select string_agg(distinct w.vat_regime || ' ' || coalesce(nullif(w.default_locale, ''), 'none'), ', ') from made m join public.workspaces w on w.id = m.ws), 'vat_registered none',
  'the place in VAT is the one the owner said, and no configuration chose a language');

-- ── the fees of a business without places ──
create function pg_temp.fees(p_name text) returns text language sql as $$
  select string_agg(format('%s-%s: %s', b.from_pct, b.to_pct, b.fee_cents), ', ' order by b.from_pct) from public.fee_bands b join made m on m.ws = b.workspace_id where m.key = p_name $$;
select is(pg_temp.fees('ready_salon FR'), '0-100: 0', 'a salon has one fee of nothing, not those of a coworking space');
select is((select string_agg(key, ', ') from made where key like 'ready%' and pg_temp.fees(key) <> '0-100: 0'), null, 'and so has every other ready-made start');
select is(pg_temp.fees('association_fr GB'), '0-100: 0', 'an association in the United Kingdom too, whose fees in euros stayed out');
select is(pg_temp.fees('association_fr FR'), '0-50: 5000, 50-100: 10000', 'the French association has its two');

-- ── used in a business that is there: a German one that charges VAT and writes in German ──
create function pg_temp.says(p_ws uuid) returns text language sql as $$
  select concat_ws(' ', w.vat_regime, case when w.vat_regime_confirmed_at is null then 'open' else 'confirmed' end, coalesce(nullif(w.default_locale, ''), 'none'), nullif(w.tax_exemption_reason, ''))
    from public.workspaces w where w.id = p_ws $$;
create function pg_temp.out_of(p jsonb) returns text language sql as $$
  select string_agg(concat_ws(' ', e->>'entity', e->>'code', e->>'field', nullif(concat_ws(' to ', e->>'source', e->>'target'), '')), ', ' order by e->>'entity', e->>'field') from jsonb_array_elements(p->'refused') e $$;
select set_config('t.de', pg_temp.makes('tiny', 'DE', 'Running')::text, true);
select set_config('t.fr', pg_temp.makes('tiny', 'FR', 'Paris')::text, true);
update public.workspaces set default_locale = 'de' where id = current_setting('t.de')::uuid;
update public.workspaces set default_locale = 'fr', vat_regime = 'not_subject', tax_exemption_reason = 'TVA non applicable' where id = current_setting('t.fr')::uuid;
insert into public.closure_days (workspace_id, day, reason) values (current_setting('t.fr')::uuid, '2031-07-14', 'nationalDay'), (current_setting('t.fr')::uuid, '2031-08-04', 'été');
update public.workspaces set feature_flags = coalesce(feature_flags, '{}') || '{"workspaceLibrary": true}' where id in (current_setting('t.fr')::uuid, current_setting('t.de')::uuid);
select set_config('t.own', pg_temp.as_owner(format('select to_jsonb(public.save_workspace_as_template(%L, ''own_paris'', ''Paris'', '''', ''private''))', current_setting('t.fr'))) #>> '{}', true);
create function pg_temp.takes_it(p_ws text, p_template uuid, p_groups text default 'null') returns jsonb language sql as $$
  select pg_temp.as_owner(format('select public.apply_workspace_template(%L, %L, %s)', current_setting(p_ws), p_template, p_groups)) $$;
create function pg_temp.shows(p_ws text, p_template uuid, p_groups text default 'null') returns jsonb language sql as $$
  select pg_temp.as_owner(format('select public.preview_workspace_template(%L, %L, %s)', current_setting(p_ws), p_template, p_groups)) $$;
create function pg_temp.french() returns uuid language sql as $$ select id from public.workspace_templates where key = 'association_fr' and owner_workspace_id is null $$;

select is(pg_temp.says(current_setting('t.de')::uuid), 'vat_registered confirmed de', 'before: it charges VAT and writes in German');
select is((select string_agg(concat_ws(' ', i->>'key', i->>'after', i->>'reason'), ', ' order by i->>'key') from jsonb_path_query(pg_temp.shows('t.de', current_setting('t.own')::uuid), '$.groups[*].items[*] ? (@.reason == "kept_here")') i),
  'default_locale de kept_here, vat_regime vat_registered kept_here', 'the preview says that both stay');
select is(pg_temp.out_of(pg_temp.takes_it('t.de', current_setting('t.own')::uuid, 'array[''wording'', ''calendar_navigation'']')),
  'closure_days holidays_elsewhere FR to DE, identity kept_here default_locale, identity kept_here vat_regime', 'so does the answer, and it names the closing days of the other country');
select is(pg_temp.says(current_setting('t.de')::uuid), 'vat_registered confirmed de', 'and nothing of it changed, the reason for an exemption did not come either');
select is((select count(*)::int from public.closure_days where workspace_id = current_setting('t.de')::uuid), 0, 'no French holiday is a closing day in Germany');
select is(pg_temp.out_of(pg_temp.takes_it('t.de', pg_temp.french(), 'array[''wording'', ''calendar_navigation'']')), null, 'the French configuration for associations names nothing there');
select is(pg_temp.says(current_setting('t.de')::uuid), 'vat_registered confirmed de', 'and changes neither');
select cmp_ok((select count(*)::int from public.closure_days where workspace_id = current_setting('t.de')::uuid), '>', 10, 'the German holidays it worked out are there, though it is of another country');

-- ── what a business did not say yet arrives, and an unknown language is refused ──
select set_config('t.new', pg_temp.as_owner('select to_jsonb(public.create_workspace(''Nothing said'', ''DE'', ''EUR'', ''Europe/Berlin'', ''dev'', false, ''{"workspaceLibrary": true}''))') #>> '{}', true);
select is(pg_temp.out_of(pg_temp.as_owner(format('select public.import_workspace_configuration(%L, ''{"workspace": {"vat_regime": "exempt", "default_locale": "fr"}}'', ''merge'')', current_setting('t.new')))), null, 'nothing is named in a business that said neither');
select is(pg_temp.says(current_setting('t.new')::uuid), 'exempt open fr', 'and both are taken');
select is(left(pg_temp.as_owner(format('select public.import_workspace_configuration(%L, ''{"workspace": {"default_locale": "pt"}}'', ''merge'')', current_setting('t.de'))) #>> '{}', 9), 'ERR DKX08', 'a language the app does not know is refused, not kept in silence');
select is(pg_temp.as_owner(format('select public.import_workspace_configuration(%L, ''{"workspace": {"vat_regime": "exempt", "default_locale": "fr"}}'', ''mirror'')->''workspace''->''vat_regime''', current_setting('t.de'))) #>> '{}', 'exempt', 'a deployment still writes what the other side has');

-- ── the preview names the holidays, for the part that has them ──
select set_config('t.es', (select ws::text from made where key = 'ready_studio ES'), true);
update public.workspaces set feature_flags = coalesce(feature_flags, '{}') || '{"workspaceLibrary": true}' where id = current_setting('t.es')::uuid;
create function pg_temp.studio() returns uuid language sql as $$ select id from public.workspace_templates where key = 'ready_studio' and owner_workspace_id is null $$;
select is(pg_temp.out_of(pg_temp.shows('t.es', pg_temp.studio())), 'closure_days holidays ES', 'the preview names the holidays the app does not have');
select is(pg_temp.shows('t.es', pg_temp.studio(), 'array[''pricing_credits'']')->'refused', '[]'::jsonb, 'and nothing when only the prices are taken');
select is(pg_temp.takes_it('t.es', pg_temp.studio(), 'array[''pricing_credits'']') ->> 'compatibility', 'supported', 'a single part is taken as well');

select * from finish();
rollback;
