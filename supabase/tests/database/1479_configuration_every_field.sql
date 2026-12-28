-- SPDX-License-Identifier: AGPL-3.0-or-later
-- A configuration that is shared names nobody: every field a configuration can hold is filled with a personal detail, one
-- after the other. Either the field does not travel, or the save is refused. Only keys that point at another row are left.
begin;
select plan(10);

create or replace function pg_temp.act_as(p_user uuid) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims', json_build_object('sub', p_user, 'role', 'authenticated')::text, true);
end $$;
create or replace function pg_temp.id(p text) returns uuid language sql as $$ select current_setting('deskilo.field.' || p)::uuid $$;
-- a configuration that holds p_value in the one field p_path, and nothing else
create or replace function pg_temp.holding(p_path text[], p_value text) returns jsonb language plpgsql as $$
declare v_step text := p_path[1]; v_rest jsonb;
begin
  if v_step is null then return to_jsonb(p_value); end if;
  v_rest := pg_temp.holding(p_path[2:], p_value);
  if right(v_step, 2) = '[]' then return jsonb_build_object(left(v_step, -2), jsonb_build_array(v_rest)); end if;
  return jsonb_build_object(case v_step when '{locale}' then 'de' else v_step end, v_rest);
end $$;
-- what a save does with p_value in the field p_id: it does not travel, it is refused, or it passes
create or replace function pg_temp.says(p_id text, p_value text) returns text language plpgsql as $$
declare v_config jsonb := pg_temp.holding(string_to_array(p_id, '.'), p_value); v_keys text[]; v_plan jsonb;
begin
  select array_agg(e->>'key') into v_keys from jsonb_array_elements(public.deployable_entities()) e;
  v_plan := public.strip_template_plan(coalesce(v_config->'floor_plan', '[]'::jsonb));
  v_config := public.strip_template_configuration(jsonb_build_object('workspace', '{}'::jsonb, 'tables', '{}'::jsonb) || v_config, v_keys) || jsonb_build_object('floor_plan', v_plan);
  if position(to_jsonb(p_value)::text in v_config::text) = 0 then return 'stays'; end if;
  begin
    perform public.configuration_text_check(pg_temp.id('a'), v_config);
  exception when others then
    return case when sqlstate = 'DKG11' and position(p_value in sqlerrm) = 0 then 'refused' else sqlstate || ' ' || sqlerrm end;
  end;
  return 'passes';
end $$;
-- a key of a row, or the key of the row it points at: made by the server from ids, never written by a person
create or replace function pg_temp.points(p_id text) returns boolean language sql as $$
  select p_id ~ '^tables\.[a-z_]+\[\]\.(row_key|activity|service|activities|rooms|group|parent|item|values|product|class_room|dimension)(\[\])?$' $$;
create or replace function pg_temp.passing(p_value text) returns text language sql as $$
  select coalesce(string_agg(r->>'id', ',' order by (r->>'id') collate "C"), '') from jsonb_array_elements(public.template_field_registry()) r
   where not pg_temp.points(r->>'id') and pg_temp.says(r->>'id', p_value) not in ('refused', 'stays') $$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select '00000000-0000-4000-8000-000000001791', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'every-field@deskilo.test', '', now(), now(), now();
update public.profiles set display_name = 'Mireille Castagnou' where id = '00000000-0000-4000-8000-000000001791';
do $$
begin
  perform pg_temp.act_as('00000000-0000-4000-8000-000000001791');
  perform set_config('deskilo.field.a', public.create_workspace('Field one', 'FR', 'EUR', 'Europe/Paris', 'dev', false, null)::text, false);
  update public.workspaces set street = '12 rue des Lilas', legal_id = '73282932000074', vat_id = 'FR44732829320' where id = pg_temp.id('a');
end $$;

select ok(jsonb_array_length(public.template_field_registry()) > 300, 'the register names every field a configuration can hold');
select is(pg_temp.passing('Mireille Castagnou'), '', 'the name of a person');
select is(pg_temp.passing('write to someone@example.org'), '', 'an e-mail address');
select is(pg_temp.passing('call 0033 612 345 678'), '', 'a telephone number');
select is(pg_temp.passing('FR76 3000 6000 0112 3456 7890 189'), '', 'a bank account');
select is(pg_temp.passing('come to 12 rue des Lilas'), '', 'the address of the business');
select is(pg_temp.passing('no. 73282932000074'), '', 'its registration number');
select is(pg_temp.passing('VAT FR44732829320'), '', 'its tax number');
select throws_ok($q$insert into public.workspace_units (workspace_id, code, label, dimension, factor_num, factor_den) values (pg_temp.id('a'), 'odd', 'Odd', 'Mireille Castagnou', 1, 1)$q$, '23514', null,
  'what a unit measures is one of a list, and never a text of a person');
select isnt(pg_temp.passing('an ordinary word'), '', 'an ordinary word is refused nowhere');
select * from finish();
rollback;
