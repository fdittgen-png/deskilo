-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4758 (1136): every Me function is always available, and each person hides what they do not use, for themself.
--   * Nothing is hidden until the person says so; hiding twice is hiding once; showing again leaves no row.
--   * A function that is always there (Home, Spaces, My data) cannot be hidden.
--   * Another person, an assistant, nobody signed in and anonymous callers neither read nor change it; nobody reads
--     the table.
--   * The calendar is no feature flag any more: no registry row, no installation key.
-- Rolled back.
begin;
select plan(13);

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select u, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'mefn-' || u || '@deskilo.test', '',
       now(), now(), now()
  from unnest(array['00000000-0000-4000-8000-0000047580a1'::uuid, '00000000-0000-4000-8000-0000047580a2'::uuid]) u;

create or replace function pg_temp.act(p_user text, p_extra jsonb default '{}') returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims',
    (jsonb_build_object('sub', '00000000-0000-4000-8000-0000047580' || p_user, 'role', 'authenticated') || p_extra)::text, true);
end $$;
create or replace function pg_temp.err(p_sql text) returns text language plpgsql as $$
begin execute p_sql; return null; exception when others then return sqlstate; end $$;
grant execute on all functions in schema pg_temp to authenticated, anon;

select pg_temp.act('a1');
set local role authenticated;
select is(public.my_me_functions_v1() -> 'hidden', '[]'::jsonb, 'nothing is hidden until the person says so');
select is(public.set_my_me_function_v1('calendar', false) -> 'hidden', '["calendar"]'::jsonb, 'the person hides the calendar');
select is(public.set_my_me_function_v1('calendar', false) -> 'hidden', '["calendar"]'::jsonb, 'hiding twice is hiding once');
select is(public.set_my_me_function_v1('discover', false) -> 'hidden', '["calendar", "discover"]'::jsonb,
          'and Discover beside it');
select is(public.set_my_me_function_v1('calendar', true) -> 'hidden', '["discover"]'::jsonb, 'showing it again brings it back');
select is(pg_temp.err($$select public.set_my_me_function_v1('home', false)$$), 'DKN02',
          'Home is always there: it cannot be hidden');
select is(pg_temp.err($$select public.set_my_me_function_v1('my_data', false)$$), 'DKN02',
          'nor My data, where the invoices received are');
select is(pg_temp.err($$select count(*) from public.me_function_preferences$$), '42501', 'nobody reads the table');
reset role;

select pg_temp.act('a2');
set local role authenticated;
select is(public.my_me_functions_v1() -> 'hidden', '[]'::jsonb, 'another person sees only their own choice');
reset role;

select pg_temp.act('a1', '{"client_id": "assistant"}'::jsonb);
set local role authenticated;
select is(pg_temp.err($$select public.set_my_me_function_v1('messages', false)$$), 'DKN01',
          'an assistant does not choose what the person''s Me space shows');
reset role;

select set_config('request.jwt.claims', '', true);
set local role authenticated;
select is(pg_temp.err($$select public.my_me_functions_v1()$$), 'DKN01', 'nor does nobody signed in');
reset role;
set local role anon;
select is(pg_temp.err($$select public.my_me_functions_v1()$$), '42501', 'anonymous callers cannot even call it');
reset role;

select is((select count(*)::int from public.feature_registry_entries where feature_key = 'meCalendar')
          + coalesce(array_position(public.installation_feature_keys(), 'meCalendar'), 0), 0,
          'the calendar is no feature flag: no registry row, no installation key');

select * from finish();
rollback;
