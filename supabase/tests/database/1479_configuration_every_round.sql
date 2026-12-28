-- SPDX-License-Identifier: AGPL-3.0-or-later
-- For every kind of business: a business made from the ready-made configuration of its kind, priced and changed by its
-- owner, is saved, another one is started from that, and both are compared. They differ in what never travels, and in nothing else.
begin;
select plan(6);

create or replace function pg_temp.id(p text) returns uuid language sql as $$ select current_setting('deskilo.round.' || p)::uuid $$;
-- a configuration in words: every key by the name of its row, the lists of names sorted, what another business has of its own left out
create or replace function pg_temp.told(p_config jsonb) returns jsonb language plpgsql as $$
declare v_text text := (p_config->'tables')::text; r record; v jsonb;
begin
  for r in select e.value->>'row_key' as k, t.key || '/' || coalesce(e.value->>'name', e.value->>'label', '') || coalesce(e.value->>'code', '') as n
             from jsonb_each(p_config->'tables') t, jsonb_array_elements(case when jsonb_typeof(t.value) = 'array' then t.value else '[]'::jsonb end) e where e.value ? 'row_key' loop
    v_text := replace(v_text, r.k, r.n);
  end loop;
  select jsonb_object_agg(t.key, case when t.key = 'floor_plan' or jsonb_typeof(t.value) <> 'array' then t.value else coalesce((
      select jsonb_agg(x.row order by x.row::text) from (
        select e.value || case when e.value ? 'rooms' then jsonb_build_object('rooms', (select jsonb_agg(m order by m) from jsonb_array_elements(e.value->'rooms') m)) else '{}'::jsonb end
                       || case when e.value ? 'activities' then jsonb_build_object('activities', (select jsonb_agg(m order by m) from jsonb_array_elements(e.value->'activities') m)) else '{}'::jsonb end as row
          from jsonb_array_elements(t.value) e) x), '[]'::jsonb) end) into v from jsonb_each(v_text::jsonb) t;
  return jsonb_build_object('tables', v, 'workspace', p_config->'workspace');
end $$;
-- the parts of two configurations that do not say the same
create or replace function pg_temp.unlike(p_one jsonb, p_two jsonb) returns text language sql as $$
  select coalesce(string_agg(s || '.' || coalesce(a.key, b.key), ',' order by s || '.' || coalesce(a.key, b.key)), '') from unnest(array['tables', 'workspace']) s,
    lateral jsonb_each(pg_temp.told(p_one)->s) a full join lateral jsonb_each(pg_temp.told(p_two)->s) b on b.key = a.key where a.value is distinct from b.value $$;
create temp table said (template text, unlike text, refused text, again text, saved text);
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select '00000000-0000-4000-8000-000000001792', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'every-round@deskilo.test', '', now(), now(), now();
update public.profiles set display_name = 'Mireille Castagnou' where id = '00000000-0000-4000-8000-000000001792';
do $$
declare t record; v_one uuid; v_two uuid; v_saved uuid; v_back uuid; v_answer jsonb; v_again jsonb; v_a jsonb; v_b jsonb;
begin
  perform set_config('request.jwt.claims', json_build_object('sub', '00000000-0000-4000-8000-000000001792', 'role', 'authenticated')::text, true);
  for t in select id, key from public.workspace_templates where visibility = 'builtin' order by key loop
    v_one := public.create_workspace('One ' || t.key, 'FR', 'EUR', 'Europe/Paris', 'dev', false, null);
    v_two := public.create_workspace('Two ' || t.key, 'FR', 'EUR', 'Europe/Paris', 'dev', false, null);
    perform public.apply_workspace_template(v_one, t.id);
    -- what the owner of the first one says: a price for everything, another name, a teacher, an address, a bank account
    update public.services set price_cents = 1500, active = true, name = name || ' x' where workspace_id = v_one;
    update public.session_entitlement_products set price_minor = 9000, active = true where workspace_id = v_one;
    if public.feature_effective(v_one, 'sessions') then insert into public.session_practitioners (workspace_id, display_name) values (v_one, 'Odile Vann'); end if;
    update public.workspaces set street = '12 rue des Lilas', postal_code = '75001', city = 'Paris', legal_id = '73282932000074', vat_id = 'FR44732829320',
           payment_instructions = '{"iban": "FR7630006000011234567890189"}', feature_flags = coalesce(feature_flags, '{}') || '{"workspaceLibrary": true}' where id = v_one;
    update public.workspaces set feature_flags = coalesce(feature_flags, '{}') || '{"workspaceLibrary": true}' where id = v_two;
    v_saved := public.save_workspace_as_template(v_one, 'mine', 'Mine', '', 'private');
    v_answer := public.apply_workspace_template(v_two, v_saved);
    v_a := public.export_workspace_configuration(v_one); v_b := public.export_workspace_configuration(v_two);
    v_again := public.apply_workspace_template(v_two, v_saved);
    v_back := public.save_workspace_as_template(v_two, 'back', 'Back', '', 'private');
    insert into said values (t.key, pg_temp.unlike(v_a, v_b), coalesce(v_answer->'refused', '[]')::text,
      pg_temp.unlike(v_b, public.export_workspace_configuration(v_two)),
      (select pg_temp.unlike(a.configuration, b.configuration) || case when a.floor_plan is distinct from b.floor_plan then ' the plan' else '' end from public.workspace_templates a, public.workspace_templates b where a.id = v_saved and b.id = v_back));
  end loop;
end $$;
select ok((select count(*) from said) >= 8, 'every ready-made configuration was tried');
select is((select string_agg(k.code, ',' order by k.code collate "C") from public.business_kinds k where k.active
            and not exists (select 1 from public.workspace_templates t where t.visibility = 'builtin' and k.code = any (t.kinds))), null, 'there is one for every kind of business');
select is((select string_agg(distinct unlike, ' | ') from said),
  'tables.sites,workspace.city,workspace.legal_id,workspace.payment_instructions,workspace.postal_code,workspace.street,workspace.vat_id',
  'the address, the numbers of the business and its account differ, and nothing else');
select is((select string_agg(template || ':' || refused, ' ' order by template collate "C") from said where refused <> '[]'), null, 'nothing was left out on the way');
select is((select string_agg(template || ':' || again, ' ' order by template collate "C") from said where again <> ''), null, 'the same one again changes nothing');
select is((select string_agg(template || ':' || saved, ' ' order by template collate "C") from said where saved <> ''), null, 'saved from there it says the same as the first');
select * from finish();
rollback;
