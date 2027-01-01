-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #5852 / 1581: how long an open form on the shared tablet waits is a setting of the business.
--   A the two rows and their defaults
--   B the owner sets both for the business, and the tablet's account reads them
--   C a value out of bounds and a person without the right are refused, and what was set stays
begin;
select plan(9);

create function pg_temp.act_as(p_user uuid) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims', jsonb_build_object(
    'sub', p_user, 'role', 'authenticated', 'aal', 'aal2')::text, true);
  execute 'set local role authenticated';
end;
$$;

-- The refusal text of a setting write as [p_user]; '' when it was saved.
create function pg_temp.write_error(p_user uuid, p_ws uuid, p_key text, p_value text) returns text
language plpgsql as $$
begin
  perform pg_temp.act_as(p_user);
  perform public.set_setting(p_ws, p_key, p_value::jsonb, 'test');
  reset role;
  return '';
exception when others then
  reset role;
  return sqlerrm;
end;
$$;

-- The two times as [p_user] reads them, "60/15".
create function pg_temp.times(p_user uuid, p_ws uuid) returns text
language plpgsql as $$
declare
  v text;
begin
  perform pg_temp.act_as(p_user);
  select string_agg(s ->> 'value', '/' order by s ->> 'key' desc) into v
    from jsonb_array_elements(public.my_settings(p_ws)) s
   where s ->> 'key' like 'kiosk.form%';
  reset role;
  return v;
end;
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select ('00000000-0000-4000-8000-00005852' || lpad(i::text, 4, '0'))::uuid,
       '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'u' || i || '@kiosk-patience.test', '', now(), now(), now()
  from generate_series(1, 2) i;
select pg_temp.act_as('00000000-0000-4000-8000-000058520001');
select set_config('t.ws', public.create_workspace('Kiosk patience', 'FR', 'EUR', 'Europe/Paris', 'dev', false, null)::text, true);
reset role;
update public.workspaces set feature_flags = coalesce(feature_flags, '{}'::jsonb) || '{"configurableSettings": true}'
 where id = current_setting('t.ws')::uuid;
-- the account of the tablet
insert into public.members (workspace_id, user_id, is_owner, is_admin, is_kiosk, status)
values (current_setting('t.ws')::uuid, '00000000-0000-4000-8000-000058520002', false, false, true, 'active');

-- ── A ──
select is(pg_temp.times('00000000-0000-4000-8000-000058520002', current_setting('t.ws')::uuid), '60/15',
  'a business that set nothing has the times of before');
select is((select count(*)::int from public.setting_definitions
            where key like 'kiosk.form%' and editable and scopes @> array['workspace']), 2, 'both are changed per business');

-- ── B ──
select is(pg_temp.write_error('00000000-0000-4000-8000-000058520001', current_setting('t.ws')::uuid, 'kiosk.form_quiet_seconds', '120'), '',
  'the owner lets the form wait two minutes');
select is(pg_temp.write_error('00000000-0000-4000-8000-000058520001', current_setting('t.ws')::uuid, 'kiosk.form_answer_seconds', '30'), '',
  'and the question half a minute');
select is(pg_temp.times('00000000-0000-4000-8000-000058520002', current_setting('t.ws')::uuid), '120/30',
  'the account of the tablet reads both');

-- ── C ──
select ok(pg_temp.write_error('00000000-0000-4000-8000-000058520001', current_setting('t.ws')::uuid, 'kiosk.form_quiet_seconds', '14') like '%is refused%',
  'a form that closes on somebody who is reading is refused');
select ok(pg_temp.write_error('00000000-0000-4000-8000-000058520001', current_setting('t.ws')::uuid, 'kiosk.form_answer_seconds', '121') like '%is refused%',
  'a question that stands for more than two minutes is refused');
select is(pg_temp.write_error('00000000-0000-4000-8000-000058520002', current_setting('t.ws')::uuid, 'kiosk.form_quiet_seconds', '300'),
  'not allowed to change this setting', 'the account of the tablet does not change them');
select is(pg_temp.times('00000000-0000-4000-8000-000058520002', current_setting('t.ws')::uuid), '120/30', 'what the owner set stays');

select * from finish();
rollback;
