-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The installation's own features. Unchosen, the personal shell is the registry's default (on); the platform owner switches
-- it off and on again, and every signed-in person reads the choice; a member, an assistant and nobody signed in cannot
-- switch it, nor can anyone switch a flag that is a business's. Rolled back.
begin;
select plan(12);

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select u, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'instfeat-' || u || '@deskilo.test', '',
       now(), now(), now()
  from unnest(array['00000000-0000-4000-8000-0000047355a1'::uuid, '00000000-0000-4000-8000-0000047355a2'::uuid]) u;
insert into public.platform_admins (user_id) values ('00000000-0000-4000-8000-0000047355a1');
delete from public.installation_features;

create or replace function pg_temp.act(p_user text, p_extra jsonb default '{}') returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims',
    (jsonb_build_object('sub', '00000000-0000-4000-8000-0000047355' || p_user, 'role', 'authenticated') || p_extra)::text, true);
end $$;
create or replace function pg_temp.err(p_sql text) returns text language plpgsql as $$
begin execute p_sql; return null; exception when others then return sqlstate; end $$;
grant execute on all functions in schema pg_temp to authenticated, anon;

select pg_temp.act('a2');
set local role authenticated;
select is(public.installation_features_v1(), '{"personalShell": true, "availabilitySearch": false}'::jsonb,
          'unchosen, the personal shell and the availability search (#2833) are the registry''s default; the Me functions are no installation flag (#4758)');
reset role;

select pg_temp.act('a2');
set local role authenticated;
select is(pg_temp.err($$select public.set_installation_feature_v1('personalShell', false)$$), 'DKN01',
          'someone who is not the platform owner cannot switch it');
reset role;

select pg_temp.act('a1', '{"client_id": "assistant"}'::jsonb);
set local role authenticated;
select is(pg_temp.err($$select public.set_installation_feature_v1('personalShell', false)$$), 'DKN01',
          'nor an assistant acting for the owner');
reset role;

select set_config('request.jwt.claims', '', true);
set local role authenticated;
select is(pg_temp.err($$select public.set_installation_feature_v1('personalShell', false)$$), 'DKN01', 'nor nobody');
reset role;

select pg_temp.act('a1');
set local role authenticated;
select is(public.installation_features_v1() ->> 'personalShell', 'true', 'after the three refusals it is as it was');
select is(public.set_installation_feature_v1('personalShell', false) ->> 'personalShell', 'false', 'the platform owner switches it off');
select is(pg_temp.err($$select public.set_installation_feature_v1('meCalendar', false)$$), 'DKN02',
          'the calendar is no installation flag any more (#4758)');
select is(pg_temp.err($$select count(*) from public.installation_features$$), '42501', 'nobody reads the table');
reset role;

select pg_temp.act('a2');
set local role authenticated;
select is(public.installation_features_v1() ->> 'personalShell', 'false', 'everyone reads the choice, and the default does not undo it');
reset role;

select pg_temp.act('a1');
set local role authenticated;
select is(public.set_installation_feature_v1('personalShell', true) ->> 'personalShell', 'true', 'and switches it on again');
reset role;

select pg_temp.act('a2');
set local role authenticated;
select is(public.installation_features_v1() ->> 'personalShell', 'true', 'which everyone reads as well');
reset role;
set local role anon;
select is(pg_temp.err($$select public.set_installation_feature_v1('personalShell', true)$$)
          || pg_temp.err($$select public.installation_features_v1()$$), '4250142501',
          'anonymous callers can neither call the switch nor read the flags');
reset role;

select * from finish();
rollback;
