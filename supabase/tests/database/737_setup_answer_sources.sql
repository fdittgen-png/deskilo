-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #3703 (configuration C2, 1137): every answer and level of the setup journey says where it came from, and "not sure
-- yet" is kept.
--   * A journey saved before 1137 reads with no sources: every answer and level is earlier.
--   * save_setup_journey_v2 stores the sources, the undecided questions and the catalogue version.
--   * The save of an app of the last release keeps the stored sources, except for a value it changes, and answers an
--     undecided question.
--   * A record is never a stored source; the codes of a refused save are mapped.
--   * The VAT regime is confirmed on its own editor (a stamp the server writes, even for the default value); a change
--     of the regime by another write leaves it unconfirmed.
-- Rolled back.
begin;
select plan(17);

insert into auth.users(id,instance_id,aud,role,email,encrypted_password,email_confirmed_at,created_at,updated_at)
select ('00000000-0000-4000-8000-0000003703'||suffix)::uuid,'00000000-0000-0000-0000-000000000000',
 'authenticated','authenticated',suffix||'@answer-sources.test','',now(),now(),now()
  from unnest(array['a1','a2']) suffix;
insert into public.workspaces(id,name,country_code,currency_code,timezone,created_by,environment,booking_rules)
values('00000000-0000-4000-8000-0000003703b1','Answer sources','DE','EUR','Europe/Berlin',
       '00000000-0000-4000-8000-0000003703a1','dev','{"open_weekdays":[1,2,3,4,5]}');
insert into public.members(id,workspace_id,user_id,is_owner,is_admin,status) values
 ('00000000-0000-4000-8000-0000003703c1','00000000-0000-4000-8000-0000003703b1','00000000-0000-4000-8000-0000003703a1',true,true,'active'),
 ('00000000-0000-4000-8000-0000003703c2','00000000-0000-4000-8000-0000003703b1','00000000-0000-4000-8000-0000003703a2',false,false,'active');

create function pg_temp.as_user(p_suffix text) returns text language sql as $$
  select set_config('request.jwt.claims',
    json_build_object('sub', '00000000-0000-4000-8000-0000003703' || p_suffix, 'role', 'authenticated')::text, true)
$$;
create function pg_temp.journey() returns jsonb language sql as $$
  select public.get_setup_journey('00000000-0000-4000-8000-0000003703b1')
$$;
create function pg_temp.err(p_sql text) returns text language plpgsql as $$
begin execute p_sql; return null; exception when others then return sqlstate; end $$;
grant execute on all functions in schema pg_temp to authenticated, anon;

-- A journey saved before 1137: answers and levels, no sources.
insert into public.workspace_setup_journeys (workspace_id, answers, levels, version)
values ('00000000-0000-4000-8000-0000003703b1', '{"vat_registered":true,"issue_invoices":true}', '{"tax":"vat"}', 4);

select pg_temp.as_user('a1');
set local role authenticated;
select is(pg_temp.journey() -> 'answer_sources', '{}'::jsonb, 'a journey from before reads with no answer source (earlier)');
select is(pg_temp.journey() -> 'level_sources', '{}'::jsonb, 'nor a level source');
select is(pg_temp.journey() ->> 'catalogue_version', null, 'nor a catalogue version');

-- The save that names its sources.
select is(public.save_setup_journey_v2('00000000-0000-4000-8000-0000003703b1',
          '{"vat_registered":true,"issue_invoices":true,"pay_online":false}', '{"tax":"vat","money":"invoices"}', 4,
          '00000000-0000-4000-8000-000000370301',
          '{"vat_registered":"owner","issue_invoices":"inferred"}', '{"tax":"recommendation","money":"owner"}',
          array['pay_online'], 1) ->> 'version', '5', 'a save that names its sources is version 5');
select is(pg_temp.journey() -> 'answer_sources', '{"vat_registered":"owner","issue_invoices":"inferred"}'::jsonb,
          'each answer keeps its source');
select is(pg_temp.journey() -> 'undecided_answers', '["pay_online"]'::jsonb, 'and "not sure yet" is kept');
select is(pg_temp.journey() ->> 'catalogue_version', '1', 'with the catalogue it was saved against');

-- The save of an app of the last release: it changes issue_invoices and answers pay_online.
select is(public.save_setup_journey('00000000-0000-4000-8000-0000003703b1',
          '{"vat_registered":true,"issue_invoices":false,"pay_online":true}', '{"tax":"vat","money":"statements"}', 5,
          '00000000-0000-4000-8000-000000370302') ->> 'version', '6', 'an older app still saves');
select is(pg_temp.journey() -> 'answer_sources', '{"vat_registered":"owner"}'::jsonb,
          'it keeps the source of an answer it left alone and drops the one of an answer it changed');
select is(pg_temp.journey() -> 'level_sources', '{"tax":"recommendation"}'::jsonb, 'the same for the levels');
select is(pg_temp.journey() -> 'undecided_answers', '[]'::jsonb, 'an undecided question it answered is answered');
select is(pg_temp.journey() ->> 'catalogue_version', '1', 'and the catalogue version stays');

-- Refusals.
select is(pg_temp.err($$select public.save_setup_journey_v2('00000000-0000-4000-8000-0000003703b1', '{}', '{}', 6,
          '00000000-0000-4000-8000-000000370303', '{"vat_registered":"record"}', '{}', null, 1)$$), 'DKN02',
          'a record is never a stored source: the app reads the record itself');
reset role;
select pg_temp.as_user('a2');
set local role authenticated;
select is(pg_temp.err($$select pg_temp.journey()$$), 'DKN01', 'a member who does not configure reads no answers');
reset role;

-- The VAT regime's confirmation.
select pg_temp.as_user('a1');
update public.workspaces set vat_regime_confirmed_at = '2000-01-01'
 where id = '00000000-0000-4000-8000-0000003703b1';
select ok((select vat_regime_confirmed_at > now() - interval '1 minute' from public.workspaces
            where id = '00000000-0000-4000-8000-0000003703b1'),
          'the editor confirms the regime, at the server''s time, even for the default value');
update public.workspaces set vat_regime = 'exempt' where id = '00000000-0000-4000-8000-0000003703b1';
select is((select vat_regime_confirmed_at from public.workspaces where id = '00000000-0000-4000-8000-0000003703b1'),
          null, 'another write that changes the regime leaves it unconfirmed');
update public.workspaces set vat_regime = 'exempt', vat_regime_confirmed_at = now()
 where id = '00000000-0000-4000-8000-0000003703b1';
select isnt((select vat_regime_confirmed_at from public.workspaces where id = '00000000-0000-4000-8000-0000003703b1'),
          null, 'the editor saving the regime with its stamp confirms the new value');

select * from finish();
rollback;
