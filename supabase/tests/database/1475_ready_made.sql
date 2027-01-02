-- SPDX-License-Identifier: AGPL-3.0-or-later
-- A new business of every kind starts from the ready-made configuration of its kind: what is missing afterwards is what
-- the configuration names, its words are in the language of the business, and applied again it changes nothing.
begin;
select plan(50);

create function pg_temp.u(n int) returns uuid language sql immutable as $$ select ('00000000-0000-4000-8000-00014720' || lpad(n::text, 4, '0'))::uuid $$;
create function pg_temp.act_as(p_who int) returns void language plpgsql as $f$
begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(p_who), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  execute 'set local role authenticated';
end $f$;
create temp table made (kind text, lang text, id uuid, answer jsonb, primary key (kind, lang));
grant all on made to authenticated;
create function pg_temp.b(p_kind text, p_lang text default 'en') returns uuid language sql as $$ select id from made where kind = p_kind and lang = p_lang $$;
create function pg_temp.tpl(p_kind text) returns uuid language sql as $$ select id from public.workspace_templates where key = 'ready_' || p_kind $$;
grant execute on all functions in schema pg_temp to authenticated;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'ready-made-' || n || '@deskilo.test', '', now(), now(), now()
  from generate_series(1, 2) n;

-- a business of [p_kind], created by person 1 from the configuration of its kind in [p_lang] (null: the creation says none)
create function pg_temp.creates(p_kind text, p_lang text, p_n int, p_country text default 'FR') returns void language plpgsql as $f$
declare k jsonb; v jsonb;
begin
  select jsonb_build_object('kind', b.code, 'more_kinds', '', 'profile_version', b.profile_version, 'profile_digest', b.profile_digest,
      'flags', b.feature_profile) || case when p_lang is null then '{}'::jsonb else jsonb_build_object('language', p_lang) end
    into k from public.business_kinds b where b.code = p_kind;
  perform pg_temp.act_as(1);
  v := public.create_business_v1(pg_temp.u(100 + p_n), 'Ready ' || p_n, p_country, 'EUR', 'Europe/Paris', 'dev', false, pg_temp.tpl(p_kind), '{}'::jsonb, k, null,
    '{"regime": "vat_registered", "rates": [{"label": "Standard", "percent": 20, "category": "S", "is_default": true}]}'::jsonb);
  reset role;
  insert into made select p_kind, coalesce(p_lang, 'none'), (v->>'workspace_id')::uuid,
    (select a.result from public.workspace_template_applications a where a.workspace_id = (v->>'workspace_id')::uuid);
end $f$;

-- every row a configuration wrote, as text; the plans that mirror the shares of a coworking space are not its rows
create function pg_temp.held(p_ws uuid) returns text language sql as $$
  select string_agg(x, E'\n' order by x collate "C") from (
    select 's' || to_jsonb(s)::text from public.services s where s.workspace_id = p_ws
    union all select 'r' || to_jsonb(r)::text from public.session_rooms r where r.workspace_id = p_ws
    union all select 'c' || to_jsonb(c)::text from public.service_categories c where c.workspace_id = p_ws
    union all select 'p' || to_jsonb(p)::text from public.session_entitlement_products p where p.workspace_id = p_ws and p.legacy is null
    union all select 'g' || to_jsonb(g)::text from public.item_groups g where g.workspace_id = p_ws
    union all select 'u' || to_jsonb(u)::text from public.workspace_units u where u.workspace_id = p_ws
    union all select 'i' || to_jsonb(i)::text from public.item_units i where i.workspace_id = p_ws) q(x) $$;
create function pg_temp.names(p_ws uuid) returns text language sql as $$
  select string_agg(name, ', ' order by sort_order) from public.services where workspace_id = p_ws $$;

do $$
declare k text; n int := 0;
begin
  foreach k in array array['studio', 'practice', 'salon', 'shop', 'service', 'freelancer'] loop
    n := n + 1; perform pg_temp.creates(k, 'en', n); perform pg_temp.creates(k, 'de', 20 + n);
  end loop;
end $$;

-- ── what is there, and what is not ──
select is((select string_agg(e->>'entity' || ' ' || (e->>'code'), ', ') from jsonb_array_elements(made.answer->'refused') e where e->>'code' <> 'price'), null,
  made.kind || ': nothing of it stayed out, only the prices are open') from made where lang = 'en' order by kind;
select is((select string_agg(s.name, ', ' order by s.name collate "C") from public.services s where s.workspace_id = made.id and (s.active or s.price_cents <> 0)), null,
  made.kind || ': nothing is offered before it has a price') from made where lang = 'en' order by kind;
do $$ begin
  perform pg_temp.act_as(1);
  perform set_config('ready.needs', (select jsonb_object_agg(k, public.template_local_needs(pg_temp.tpl(k)))::text
    from unnest(array['studio', 'practice', 'salon', 'shop', 'service', 'freelancer']) k), true);
  reset role;
end $$;
select is((select string_agg(n.x, ', ' order by n.x collate "C") from jsonb_array_elements(current_setting('ready.needs')::jsonb -> made.kind) e, jsonb_array_elements_text(e->'names') n(x)
            where e->>'slot' = 'prices'),
  (select string_agg(q.name, ', ' order by q.name collate "C") from (select name from public.services where workspace_id = made.id
     union all select name from public.session_entitlement_products where workspace_id = made.id and legacy is null) q),
  made.kind || ': every price is named as a local need') from made where lang = 'en' order by kind;
select is((select count(*)::int from public.session_practitioners p join made on made.id = p.workspace_id), 0, 'nobody comes with a configuration');
select is((select string_agg(public.setup_main_kind(made.id), ',' order by kind) from made where lang = 'en'), (select string_agg(kind, ',' order by kind) from made where lang = 'en'), 'each business is of its kind');
select is((select string_agg(k || ' ' || (select count(*) from jsonb_array_elements(current_setting('ready.needs')::jsonb -> k) e where e->>'slot' = 'class_teacher'), ', ' order by k)
    from unnest(array['studio', 'practice', 'salon', 'shop', 'service', 'freelancer']) k),
  'freelancer 0, practice 1, salon 1, service 0, shop 0, studio 1', 'who gives a class or an appointment is a local need where there is one');
select ok((select bool_and(exists (select 1 from jsonb_array_elements(current_setting('ready.needs')::jsonb -> k) e where e->>'slot' = 'legal_identity'))
    from unnest(array['studio', 'practice', 'salon', 'shop', 'service', 'freelancer']) k), 'and so is the address of the business');
select ok((select count(*) > 10 from public.closure_days d where d.workspace_id = pg_temp.b('shop')), 'the holidays are those of the country');

-- ── the named needs, filled in ──
create function pg_temp.can(p_kind text) returns text language sql as $$
  select g || ' ' || (r->>'state') || coalesce(' ' || (r->>'missing'), '')
    from (select public.setup_goal_table()->'order'->p_kind->>0 as g) x, lateral (select public.setup_goal_ready(pg_temp.b(p_kind), x.g) as r) y $$;
select is(pg_temp.can(k), w, k || ': before, the goal lacks what was named') from (values ('studio', 'class_booking missing no_class'),
  ('practice', 'appointment missing no_service'), ('salon', 'appointment missing no_service'), ('shop', 'invoice missing no_identity'),
  ('service', 'invoice missing no_identity'), ('freelancer', 'invoice missing no_identity')) v(k, w);
update public.workspaces w set street = '1 rue du Test', city = 'Paris', postal_code = '75001', legal_id = '30326504500017', vat_id = 'FR40303265045'
  from made where made.id = w.id and made.lang = 'en';
update public.services s set price_cents = 2000, active = true from made where made.id = s.workspace_id and made.lang = 'en';
update public.session_entitlement_products p set price_minor = 9000, active = true from made where made.id = p.workspace_id and made.lang = 'en' and p.legacy is null;
do $$
declare m record; v_who uuid; v_class uuid; v_at timestamptz := date_trunc('day', now()) + interval '3 days 10 hours';
begin
  for m in select * from made where lang = 'en' loop
    if m.kind in ('studio', 'practice', 'salon') then
      insert into public.session_practitioners (workspace_id, display_name) values (m.id, 'Somebody') returning id into v_who;
      insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id) select m.id, v_who, s.id from public.services s where s.workspace_id = m.id;
      insert into public.session_practitioner_hours (workspace_id, practitioner_id, weekday, starts, ends, available) select m.id, v_who, d, '09:00', '17:00', true from generate_series(1, 5) d;
    else
      perform pg_temp.act_as(1);
      perform public.billing_customer_create_v1(m.id, '{"first_name": "Une", "last_name": "Cliente", "street": "2 rue du Test", "city": "Paris", "postal_code": "75002", "country_code": "FR"}'::jsonb);
      reset role;
    end if;
    if m.kind = 'studio' then
      select s.id into v_class from public.services s where s.workspace_id = m.id and s.name = 'Yoga class';
      insert into public.sessions (workspace_id, service_id, practitioner_id, room_id, starts_at, ends_at, occupied, capacity, origin, state)
      select m.id, v_class, v_who, r.id, v_at, v_at + interval '1 hour', tstzrange(v_at, v_at + interval '1 hour'), 12, 'single', 'scheduled' from public.session_rooms r where r.workspace_id = m.id;
    end if;
  end loop;
end $$;
-- what members may do is the owner's to say: no configuration gives the right to book
update public.workspaces w set role_permissions = role_permissions || '{"member": ["makeReservations"]}' from made where made.id = w.id and made.lang = 'en';
select is(pg_temp.can(k), (public.setup_goal_table()->'order'->k->>0) || ' ready', k || ': once the needs are filled in, its usual goal is ready')
  from unnest(array['studio', 'practice', 'salon', 'shop', 'service', 'freelancer']) k;

-- ── the language ──
select is(pg_temp.names(pg_temp.b('salon', 'de')), 'Haarschnitt, Waschen, Schneiden, Föhnen, Waschen und Föhnen, Kinderhaarschnitt, Haarfarbe', 'in German the names are German');
select is((select string_agg(name, ', ' order by name) from public.item_groups where workspace_id = pg_temp.b('shop', 'de')), 'Geschenke, Schreibwaren, Verpackung', 'so are those of the groups');
select is((select label from public.workspace_units where workspace_id = pg_temp.b('shop', 'de') and code = 'box_12'), 'Karton mit 12 Stück', 'and those of the units');
select is((select count(distinct c.label) || ' ' || count(*) from public.services s join public.service_categories c on c.id = s.category_id join public.item_groups g on g.id = s.group_id
  where s.workspace_id = pg_temp.b('shop')), '1 5', 'each article of the shop has its category and its group');
select is(pg_temp.names(pg_temp.b('service')), 'First visit, Call-out, Hour of work, Regular maintenance', 'in English they are English');
do $$ begin perform pg_temp.creates('service', null, 40); end $$;
select is(pg_temp.names(pg_temp.b('service', 'none')), 'Première visite, Déplacement, Heure de travail, Entretien régulier', 'a creation that names no language takes the one of the business');
update public.workspaces set default_locale = 'it' where id = pg_temp.b('service', 'none');

-- ── applied again ──
do $$
declare m record; v text := ''; a text; r jsonb;
begin
  for m in select * from made loop
    a := pg_temp.held(m.id);
    perform pg_temp.act_as(1);
    perform public.apply_workspace_template(m.id, pg_temp.tpl(m.kind));
    reset role;
    if pg_temp.held(m.id) is distinct from a then v := v || m.kind || ' ' || m.lang || ' '; end if;
    update public.workspaces set default_locale = case m.lang when 'de' then 'es' else 'de' end where id = m.id;
    perform pg_temp.act_as(1);
    r := public.preview_workspace_template(m.id, pg_temp.tpl(m.kind));
    if r::text like '%"scope": "row"%' then v := v || 'preview ' || m.kind || ' ' || m.lang || ' '; end if;
    perform public.apply_workspace_template(m.id, pg_temp.tpl(m.kind));
    reset role;
    if pg_temp.held(m.id) is distinct from a then v := v || 'language ' || m.kind || ' ' || m.lang || ' '; end if;
  end loop;
  perform set_config('ready.again', v, true);
end $$;
select is(current_setting('ready.again'), '', 'applied twice changes nothing, also after the language changed');

-- ── what is read before anything is applied ──
update public.profiles set preferred_locale = 'es' where id = pg_temp.u(2);
select pg_temp.act_as(2);
select is(public.inspect_workspace_template(pg_temp.tpl('studio'))->'template'->>'name', 'Estudio de yoga y movimiento', 'the inspection is in the language of the reader');
select is((select string_agg(k, ',') from unnest(array['studio', 'practice', 'salon', 'shop', 'service', 'freelancer']) k
  where public.inspect_workspace_template(pg_temp.tpl(k))->>'status' <> 'ok'), null, 'and knows every field');
select is((select e->'kinds' from jsonb_array_elements(public.search_workspace_templates('Friseursalon')->'items') e), '["salon"]'::jsonb,
  'the search finds a configuration by its name in any language and says for which kinds it is');
select is((select string_agg(e->>'key', ',' order by e->>'key') from jsonb_array_elements(public.search_workspace_templates('')->'items') e where e->>'visibility' = 'builtin' and e->'kinds' = '[]'), null,
  'no ready-made configuration is without a kind');
select is((select jsonb_object_agg(substr(e->>'key', 7), e->'holds') from jsonb_array_elements(public.search_workspace_templates('', '{}', '{}', 100)->'items') e where e->>'key' like 'ready\_%' and e->>'visibility' = 'builtin'),
  '{"studio": {"classes": 3, "courses": 1, "appointments": 1, "passes": 2}, "practice": {"appointments": 4, "passes": 1}, "salon": {"appointments": 5},
    "shop": {"articles": 5}, "service": {"services": 4}, "freelancer": {"services": 5}}'::jsonb, 'the search says what each of the six holds');
select is((select count(*)::int from jsonb_array_elements(public.search_workspace_templates('', '{}', '{}', 100)->'items') e where e ? 'configuration' or e ? 'floor_plan'), 0, 'and never the contents themselves');
reset role;
select is((select public.workspace_template_holds(t.configuration, t.floor_plan) from public.workspace_templates t where t.key = 'tiny' and t.visibility = 'builtin'),
  '{"levels": 2, "desks": 4, "seats": 8}'::jsonb, 'of a plan it counts the floors, the desks and the seats');
select is((select string_agg(k, ',') from public.workspace_templates t, unnest(t.kinds) k where not exists (select 1 from public.business_kinds b where b.code = k)), null, 'every kind named is one the server knows');

select * from finish();
rollback;
