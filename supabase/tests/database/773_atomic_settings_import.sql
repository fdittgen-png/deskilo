-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #3713 (slice 3, 1181): the settings a workspace file brings are written whole or not at all. Rolled back.
begin;
select plan(19);

insert into auth.users(id,instance_id,aud,role,email,encrypted_password,email_confirmed_at,created_at,updated_at)
select ('00000000-0000-4000-8000-0000003714'||suffix)::uuid,'00000000-0000-0000-0000-000000000000',
 'authenticated','authenticated',suffix||'@atomic-import.test','',now(),now(),now()
  from unnest(array['a1','a2','a3']) suffix;
-- an administrator here may change the settings and the configuration, not the integrations
insert into public.workspaces(id,name,country_code,currency_code,timezone,created_by,environment,feature_flags,role_permissions)
values('00000000-0000-4000-8000-0000003714b1','Atomic import','DE','EUR','Europe/Berlin',
       '00000000-0000-4000-8000-0000003714a1','dev','{}','{"admin":["workspaceSettings","manageConfiguration"]}');
insert into public.members(id,workspace_id,user_id,is_owner,is_admin,status) values
 ('00000000-0000-4000-8000-0000003714c1','00000000-0000-4000-8000-0000003714b1','00000000-0000-4000-8000-0000003714a1',true,true,'active'),
 ('00000000-0000-4000-8000-0000003714c2','00000000-0000-4000-8000-0000003714b1','00000000-0000-4000-8000-0000003714a2',false,true,'active'),
 ('00000000-0000-4000-8000-0000003714c3','00000000-0000-4000-8000-0000003714b1','00000000-0000-4000-8000-0000003714a3',false,false,'active');
insert into public.workspace_setup_journeys (workspace_id, answers, levels, version)
values ('00000000-0000-4000-8000-0000003714b1', '{"issue_invoices":false}', '{"money":"statements"}', 2);

create function pg_temp.as_user(p_suffix text) returns text language sql as $$
  select set_config('request.jwt.claims',
    json_build_object('sub', '00000000-0000-4000-8000-0000003714' || p_suffix, 'role', 'authenticated')::text, true)
$$;
create function pg_temp.import(p_currency text, p_version int, p_request text) returns jsonb language sql as $$
  select public.import_workspace_settings_v1('00000000-0000-4000-8000-0000003714b1', p_request::uuid,
    'fr', p_currency, 'Europe/Paris', '{"iban":"FR7630006000011234567890189"}'::jsonb, '{"invoicing":true}'::jsonb,
    '{"issue_invoices":true}'::jsonb, '{"money":"invoices"}'::jsonb, p_version)
$$;
create function pg_temp.row() returns text language sql as $$
  select country_code || '|' || currency_code || '|' || timezone || '|' || coalesce(feature_flags ->> 'invoicing', '-')
    from public.workspaces where id = '00000000-0000-4000-8000-0000003714b1'
$$;
create function pg_temp.version() returns int language sql as $$
  select (public.get_setup_journey('00000000-0000-4000-8000-0000003714b1') ->> 'version')::int
$$;
create function pg_temp.err(p_sql text) returns text language plpgsql as $$
begin execute p_sql; return null; exception when others then return sqlstate; end $$;
grant execute on all functions in schema pg_temp to authenticated, anon;

select pg_temp.as_user('a1');
set local role authenticated;

-- a part that is refused leaves every part as it was: a currency that is not a code
select isnt(pg_temp.err($$select pg_temp.import('EURO', 2, '00000000-0000-4000-8000-000000371401')$$), null,
            'a currency that is not a code refuses the import');
select is(pg_temp.row(), 'DE|EUR|Europe/Berlin|-', 'nothing of the settings is written');
select is(pg_temp.version(), 2, 'nor the journey');

-- a journey saved meanwhile refuses the whole as well
select is(pg_temp.err($$select pg_temp.import('EUR', 1, '00000000-0000-4000-8000-000000371402')$$), '40001',
          'a journey saved meanwhile refuses the import');
select is(pg_temp.row(), 'DE|EUR|Europe/Berlin|-', 'and the settings stay as they were');

-- all of it, together
select is(pg_temp.import('eur', 2, '00000000-0000-4000-8000-000000371403') ->> 'status', 'applied',
          'the settings, the features and the journey are written together');
select is(pg_temp.row(), 'FR|EUR|Europe/Paris|true', 'the locale and the feature are written');
select is((select payment_instructions ->> 'iban' from public.workspaces where id = '00000000-0000-4000-8000-0000003714b1'),
          'FR7630006000011234567890189', 'and the payment instructions');
select is(pg_temp.version(), 3, 'and the journey, version 3');

-- the same request again: the same values, the journey answered once
select is(pg_temp.import('eur', 2, '00000000-0000-4000-8000-000000371403') ->> 'status', 'applied',
          'the same request again answers as the first');
select is(pg_temp.row(), 'FR|EUR|Europe/Paris|true', 'with the same settings');
select is(pg_temp.version(), 3, 'and the journey not written twice');

-- money off: the payment instructions are refused, and nothing is written; switched on by the same file, they go with it
reset role;
update public.workspaces set feature_flags = feature_flags || '{"moneyTab":false}'
 where id = '00000000-0000-4000-8000-0000003714b1';
set local role authenticated;
select is(pg_temp.err($$select public.import_workspace_settings_v1('00000000-0000-4000-8000-0000003714b1',
          '00000000-0000-4000-8000-000000371406', 'BE', 'EUR', 'Europe/Brussels', '{"iban":"BE68539007547034"}'::jsonb,
          '{}'::jsonb)$$), '55000', 'with money off, the payment instructions are refused');
select is(pg_temp.row(), 'FR|EUR|Europe/Paris|true', 'and nothing of the import is written');
select is(public.import_workspace_settings_v1('00000000-0000-4000-8000-0000003714b1',
          '00000000-0000-4000-8000-000000371407', 'FR', 'EUR', 'Europe/Paris', '{"iban":"BE68539007547034"}'::jsonb,
          '{"moneyTab":true}'::jsonb) ->> 'status', 'applied', 'a file that switches money on brings its instructions');
reset role;
update public.workspaces set payment_instructions = '{"iban":"FR7630006000011234567890189"}'
 where id = '00000000-0000-4000-8000-0000003714b1';
set local role authenticated;

-- who may: an administrator without the integrations right changes the locale, never the payment instructions
reset role;
select pg_temp.as_user('a2');
set local role authenticated;
select is(pg_temp.err($$select public.import_workspace_settings_v1('00000000-0000-4000-8000-0000003714b1',
          '00000000-0000-4000-8000-000000371405', 'DE', 'EUR', 'Europe/Berlin', '{"iban":"DE89370400440532013000"}'::jsonb,
          null)$$), 'DKN01', 'an administrator without the integrations right may not change the payment instructions');
reset role;
select is((select payment_instructions ->> 'iban' from public.workspaces where id = '00000000-0000-4000-8000-0000003714b1'),
          'FR7630006000011234567890189', 'and nothing of the import is written');
select pg_temp.as_user('a3');
set local role authenticated;
select is(pg_temp.err($$select pg_temp.import('EUR', 3, '00000000-0000-4000-8000-000000371404')$$), 'DKN01',
          'an ordinary member is refused');
select is(pg_temp.err($$select public.import_workspace_settings_v1('00000000-0000-4000-8000-0000003714b1', null, 'FR', 'EUR',
          'Europe/Paris', null, null)$$), 'DKN01', 'refused before anything else, a missing request too');

select * from finish();
rollback;
