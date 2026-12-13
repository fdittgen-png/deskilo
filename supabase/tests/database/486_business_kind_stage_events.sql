-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4168 (A1, 0835): what a kind's confirmation did, observed on the server. The
-- stage adapter refuses a profile that is no longer the one reviewed (nothing
-- written, the refusal recorded), saves the kind and records that stage, writes
-- the confirmed features against the read-set; #3713 (1171): a refused feature
-- write refuses the whole confirmation, the kind rolled back with it and the
-- moved features named; the same request answers the same outcome
-- and writes nothing again; a recorded stage is never changed or deleted; only
-- the owner of THAT business reads the events and nobody writes them directly.
begin;
select plan(29);

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select x, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'kc4168-' || x || '@deskilo.test', '', now(), now(), now()
  from unnest(array['00000000-0000-4000-8000-000000048601','00000000-0000-4000-8000-000000048602','00000000-0000-4000-8000-000000048603']::uuid[]) x;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags)
values ('00000000-0000-4000-8000-000000048610', 'Kind A', 'FR', 'EUR', 'Europe/Paris', '00000000-0000-4000-8000-000000048601', '{"configurableSettings": true}'),
       ('00000000-0000-4000-8000-000000048611', 'Kind B', 'FR', 'EUR', 'Europe/Paris', '00000000-0000-4000-8000-000000048603', '{"configurableSettings": true}');
insert into public.members (workspace_id, user_id, is_owner, is_admin, status, joined_at)
values ('00000000-0000-4000-8000-000000048610', '00000000-0000-4000-8000-000000048601', true, true, 'active', '2026-01-01'),
       ('00000000-0000-4000-8000-000000048610', '00000000-0000-4000-8000-000000048602', false, false, 'active', '2026-01-01'),
       ('00000000-0000-4000-8000-000000048611', '00000000-0000-4000-8000-000000048603', true, true, 'active', '2026-01-01');

create function pg_temp.as_user(p_user text, p_sql text, p_client text default null) returns text language plpgsql as $f$
declare v text;
begin
  perform set_config('request.jwt.claims',
    (json_build_object('sub', p_user, 'role', 'authenticated', 'aal', 'aal2')::jsonb
      || case when p_client is null then '{}'::jsonb else jsonb_build_object('client_id', p_client) end)::text, true);
  perform set_config('request.jwt.claim.sub', p_user, true);
  execute 'set local role authenticated';
  execute p_sql into v;
  execute 'reset role';
  return coalesce(nullif(v, ''), 'ok');
exception when others then
  execute 'reset role';
  return 'ERR ' || sqlstate;
end $f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

create function pg_temp.apply(p_user text, p_request text, p_kind text, p_version text, p_digest text,
                              p_flags text default '{}', p_expected text default null, p_client text default null)
returns text language sql as $f$
  select pg_temp.as_user(p_user, format($s$select public.apply_business_kind_v1(%L, %L, %L, '', %s, %L, %L::jsonb, %L::jsonb)::text$s$,
    '00000000-0000-4000-8000-000000048610', p_request, p_kind, p_version, p_digest, p_flags, p_expected), p_client)
$f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

select set_config('t.ver', (select profile_version::text from public.business_kinds where code = 'freelancer'), false);
select set_config('t.dig', (select profile_digest from public.business_kinds where code = 'freelancer'), false);
select set_config('t.pver', (select profile_version::text from public.business_kinds where code = 'practice'), false);
select set_config('t.pdig', (select profile_digest from public.business_kinds where code = 'practice'), false);

-- the confirmation: the kind and its features
select set_config('t.a', pg_temp.apply('00000000-0000-4000-8000-000000048601', '00000000-0000-4000-8000-000000048640', 'freelancer', current_setting('t.ver'), current_setting('t.dig'),
  '{"placeBooking": false, "invoicing": true}', '{"placeBooking": true}'), false);
select is(current_setting('t.a')::jsonb ->> 'kind_stage' || '|' || (current_setting('t.a')::jsonb ->> 'flags_stage'), 'applied|applied',
  'the owner confirms the kind and its features: both stages applied');
select is((select setting_value from (select public.setting_value('00000000-0000-4000-8000-000000048610', 'business.kind') #>> '{}' as setting_value) s), 'freelancer', 'the kind is saved');
select is((select count(*)::int from public.configuration_choice_events where workspace_id = '00000000-0000-4000-8000-000000048610' and request_id = '00000000-0000-4000-8000-000000048640'), 2, 'one event per stage');
select is((select source ->> 'profile_digest' from public.configuration_choice_events where request_id = '00000000-0000-4000-8000-000000048640' and stage = 'kind'),
  current_setting('t.dig'), 'the event names the reviewed source: kind, version and digest');
select is((select (changed -> 'placeBooking' ->> 'before_present')::boolean from public.configuration_choice_events where request_id = '00000000-0000-4000-8000-000000048640' and stage = 'flags'),
  false, 'the features stage records the raw value before: here the flag was absent, which is not false');
select is((select changed -> 'placeBooking' -> 'after' from public.configuration_choice_events where request_id = '00000000-0000-4000-8000-000000048640' and stage = 'flags'),
  'false'::jsonb, 'and after');

-- the same request again
select is(pg_temp.apply('00000000-0000-4000-8000-000000048601', '00000000-0000-4000-8000-000000048640', 'freelancer', current_setting('t.ver'), current_setting('t.dig'),
  '{"placeBooking": false, "invoicing": true}', '{"placeBooking": true}')::jsonb ->> 'replayed', 'true',
  'the same request answers what it recorded');
select is((select count(*)::int from public.configuration_choice_events where workspace_id = '00000000-0000-4000-8000-000000048610'), 2, 'and records nothing again');

-- a profile that is no longer the one reviewed
select is(pg_temp.apply('00000000-0000-4000-8000-000000048601', '00000000-0000-4000-8000-000000048641', 'practice', '1', 'not-the-digest')::jsonb ->> 'refusal', 'profile_changed',
  'a profile other than the reviewed one is refused, with its typed reason');
select is(public.setting_value('00000000-0000-4000-8000-000000048610', 'business.kind') #>> '{}', 'freelancer', 'and nothing is written');
select is((select outcome || '|' || refusal from public.configuration_choice_events where request_id = '00000000-0000-4000-8000-000000048641' and stage = 'kind'),
  'refused|profile_changed', 'the refusal is recorded');

-- #3713 -- the read-set moved meanwhile: the whole confirmation is refused, another kind included
select set_config('t.m', pg_temp.apply('00000000-0000-4000-8000-000000048601', '00000000-0000-4000-8000-000000048642', 'practice', current_setting('t.pver'), current_setting('t.pdig'),
  '{"invoicing": false}', '{"invoicing": false}'), false);
select is(current_setting('t.m')::jsonb ->> 'kind_stage' || '|' || (current_setting('t.m')::jsonb ->> 'flags_stage') || '|' || (current_setting('t.m')::jsonb ->> 'refusal'),
  'refused|refused|flags_moved', 'features planned on a read-set that moved refuse the whole confirmation');
select is(current_setting('t.m')::jsonb -> 'moved', '["invoicing"]'::jsonb, 'the answer names the features that moved, as data');
select is(public.setting_value('00000000-0000-4000-8000-000000048610', 'business.kind') #>> '{}', 'freelancer', 'the other kind is not saved: nothing is written');
select is((select (feature_flags ->> 'invoicing')::boolean from public.workspaces where id = '00000000-0000-4000-8000-000000048610'), true, 'nor any feature');
select is((select string_agg(stage || ':' || outcome || ':' || refusal, ',' order by stage) from public.configuration_choice_events where request_id = '00000000-0000-4000-8000-000000048642'),
  'flags:refused:DK409,kind:refused:flags_moved', 'both stages are recorded as refused, with their typed reasons');

-- who may
select is(pg_temp.apply('00000000-0000-4000-8000-000000048602', '00000000-0000-4000-8000-000000048643', 'freelancer', current_setting('t.ver'), current_setting('t.dig')), 'ERR DKN01', 'an ordinary member is refused');
select is(pg_temp.apply('00000000-0000-4000-8000-000000048601', '00000000-0000-4000-8000-000000048644', 'freelancer', current_setting('t.ver'), current_setting('t.dig'), '{}', null, 'assistant'), 'ERR DKN01', 'an assistant session is refused');
select is((select count(*)::int from public.configuration_choice_events where request_id in ('00000000-0000-4000-8000-000000048643', '00000000-0000-4000-8000-000000048644')), 0, 'and neither leaves an event');

-- the record
select throws_ok($$update public.configuration_choice_events set outcome = 'applied'$$, 'DKK02',
  'a recorded configuration stage is never changed or deleted', 'a recorded stage is never changed');
select throws_ok($$delete from public.configuration_choice_events$$, 'DKK02',
  'a recorded configuration stage is never changed or deleted', 'nor deleted');
select ok(not has_table_privilege('authenticated', 'public.configuration_choice_events', 'insert'), 'no client writes an event');
select is(pg_temp.as_user('00000000-0000-4000-8000-000000048601', $q$select count(*)::text from public.configuration_choice_events$q$), '5',
  'the owner reads the events of their business: two stages, the refusal and two more');
select is(pg_temp.as_user('00000000-0000-4000-8000-000000048602', $q$select count(*)::text from public.configuration_choice_events$q$), '0',
  'an ordinary member reads none');

-- a recorded stage goes with its business, and only with it (the cascade of a
-- deleted workspace is not a deletion of the record)
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by)
values ('00000000-0000-4000-8000-000000048612', 'Kind C', 'FR', 'EUR', 'Europe/Paris', '00000000-0000-4000-8000-000000048601');
insert into public.configuration_choice_events (workspace_id, request_id, stage, outcome, actor_user_id, source)
values ('00000000-0000-4000-8000-000000048612', '00000000-0000-4000-8000-000000048690', 'kind', 'applied', '00000000-0000-4000-8000-000000048601', '{}'),
       ('00000000-0000-4000-8000-000000048612', '00000000-0000-4000-8000-000000048690', 'flags', 'applied', '00000000-0000-4000-8000-000000048601', '{}');
select set_config('t.others', (select count(*)::text from public.configuration_choice_events where workspace_id <> '00000000-0000-4000-8000-000000048612'), false);
select throws_ok($$delete from public.configuration_choice_events where workspace_id = '00000000-0000-4000-8000-000000048612'$$, 'DKK02', null,
  'a recorded stage is not deleted while its business exists');
select is((select count(*)::int from public.configuration_choice_events where workspace_id = '00000000-0000-4000-8000-000000048612'), 2,
  'both stages are still there');
select lives_ok($$delete from public.workspaces where id = '00000000-0000-4000-8000-000000048612'$$,
  'a business that confirmed a kind can be deleted');
select is((select count(*)::int from public.configuration_choice_events where workspace_id = '00000000-0000-4000-8000-000000048612'), 0,
  'its recorded stages went with it');
select is((select count(*)::text from public.configuration_choice_events), current_setting('t.others'),
  'every other business keeps its own');

select * from finish();
rollback;
