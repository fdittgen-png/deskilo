-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #3713 (slice 2, 1175): the levels the owner applies are written whole or not at all. apply_setup_levels_v1 writes
-- the features and the journey together; when the features moved, or the journey moved, nothing is written and the
-- answer says which. Rolled back.
begin;
select plan(12);

insert into auth.users(id,instance_id,aud,role,email,encrypted_password,email_confirmed_at,created_at,updated_at)
select ('00000000-0000-4000-8000-0000003713'||suffix)::uuid,'00000000-0000-0000-0000-000000000000',
 'authenticated','authenticated',suffix||'@atomic-levels.test','',now(),now(),now()
  from unnest(array['a1','a2']) suffix;
insert into public.workspaces(id,name,country_code,currency_code,timezone,created_by,environment,feature_flags)
values('00000000-0000-4000-8000-0000003713b1','Atomic levels','DE','EUR','Europe/Berlin',
       '00000000-0000-4000-8000-0000003713a1','dev','{}');
insert into public.members(id,workspace_id,user_id,is_owner,is_admin,status) values
 ('00000000-0000-4000-8000-0000003713c1','00000000-0000-4000-8000-0000003713b1','00000000-0000-4000-8000-0000003713a1',true,true,'active'),
 ('00000000-0000-4000-8000-0000003713c2','00000000-0000-4000-8000-0000003713b1','00000000-0000-4000-8000-0000003713a2',false,false,'active');
insert into public.workspace_setup_journeys (workspace_id, answers, levels, version)
values ('00000000-0000-4000-8000-0000003713b1', '{"issue_invoices":false}', '{"money":"statements"}', 4);

create function pg_temp.as_user(p_suffix text) returns text language sql as $$
  select set_config('request.jwt.claims',
    json_build_object('sub', '00000000-0000-4000-8000-0000003713' || p_suffix, 'role', 'authenticated')::text, true)
$$;
create function pg_temp.apply(p_flags text, p_expected text, p_version int, p_request text) returns jsonb language sql as $$
  select public.apply_setup_levels_v1('00000000-0000-4000-8000-0000003713b1', p_flags::jsonb, p_expected::jsonb,
    '{"issue_invoices":true}'::jsonb, '{"money":"invoices"}'::jsonb, p_version, p_request::uuid)
$$;
create function pg_temp.flag() returns text language sql as $$
  select feature_flags ->> 'invoicing' from public.workspaces where id = '00000000-0000-4000-8000-0000003713b1'
$$;
create function pg_temp.version() returns int language sql as $$
  select (public.get_setup_journey('00000000-0000-4000-8000-0000003713b1') ->> 'version')::int
$$;
create function pg_temp.err(p_sql text) returns text language plpgsql as $$
begin execute p_sql; return null; exception when others then return sqlstate; end $$;
grant execute on all functions in schema pg_temp to authenticated, anon;

select pg_temp.as_user('a1');
set local role authenticated;

-- both written
select is(pg_temp.apply('{"invoicing":true}', null, 4, '00000000-0000-4000-8000-000000371301') ->> 'status', 'applied',
          'the features and the journey are applied together');
select is(pg_temp.flag(), 'true', 'the feature is written');
select is(pg_temp.version(), 5, 'and the journey is saved, version 5');

-- the features moved since they were read: nothing written
select is(pg_temp.apply('{"invoicing":false}', '{"invoicing":false}', 5, '00000000-0000-4000-8000-000000371302'),
          '{"status":"refused","refusal":"flags_moved","moved":["invoicing"]}'::jsonb,
          'features planned on a read-set that moved refuse the whole, the moved feature named');
select is(pg_temp.flag(), 'true', 'the feature is not written');
select is(pg_temp.version(), 5, 'nor the journey');

-- the journey moved since it was read: the features are not written either
select is(pg_temp.apply('{"invoicing":false}', '{"invoicing":true}', 3, '00000000-0000-4000-8000-000000371303') ->> 'refusal',
          'journey_moved', 'a journey saved meanwhile refuses the whole');
select is(pg_temp.flag(), 'true', 'the feature stays as it was: never applied without its journey');
select is(pg_temp.version(), 5, 'the other configurer''s journey stands');

-- refusals
select is(pg_temp.err($$select pg_temp.apply('{}', null, 5, null)$$), 'DKX11', 'a request without its identifier is refused');
reset role;
select pg_temp.as_user('a2');
set local role authenticated;
select is(pg_temp.err($$select pg_temp.apply('{"invoicing":false}', null, 5, '00000000-0000-4000-8000-000000371304')$$),
          'DKN01', 'an ordinary member is refused');
reset role;
select is(pg_temp.flag(), 'true', 'and writes nothing');

select * from finish();
rollback;
