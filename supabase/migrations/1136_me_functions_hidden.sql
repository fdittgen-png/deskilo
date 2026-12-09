-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: transforming
-- apps: additive
-- (one table and three functions added; the meCalendar registry row deleted, and with it an installation's stored
-- choice of it, which nothing reads any more; installation_feature_keys restated)
--
-- #4758 -- the functions of the Me space are always available (owner, 9 December 2026): no business feature switch and
-- no installation switch decides them. Each person hides what they do not use, for themself, in their own profile
-- settings:
--   * `me_function_preferences`: one row per person and hidden function. A function shown again has no row: nothing
--     else of the person is touched, so showing it again loses nothing. Closed to every client; only the two functions
--     below read or write it, for the person calling, never an assistant.
--   * `my_me_functions_v1()`: the functions the caller hides.
--   * `set_my_me_function_v1(p_function, p_shown)`: hides or shows one of them.
-- The functions a person may hide (me_hideable_functions()): the calendar, shared meetings, the calendar's export and
-- subscription, Discover and Messages. Home (and what the person has to pay), their spaces, My data (the invoices they
-- received) and Me itself are always there.
-- `meCalendar` is no feature any more: its registry row goes, and the installation decides only the personal shell.
-- The installation's stored choices table (1133) stays, read for the personal shell only.

-- BEGIN FEATURE REGISTRY ROWS (dart run tool/build_feature_registry_sql.dart)
delete from public.feature_registry_entries where feature_key = 'meCalendar';
-- END FEATURE REGISTRY ROWS

-- restates 1133: 1 of 3 lines change
create or replace function public.installation_feature_keys()
returns text[] language sql immutable set search_path = public as $fn$
  select array['personalShell']::text[];
$fn$;
revoke execute on function public.installation_feature_keys() from public, anon, authenticated;

create or replace function public.me_hideable_functions()
returns text[] language sql immutable set search_path = public as $fn$
  select array['calendar', 'meetings', 'calendar_feed', 'discover', 'messages']::text[];
$fn$;
revoke execute on function public.me_hideable_functions() from public, anon, authenticated;

create table if not exists public.me_function_preferences (
  user_id uuid not null references auth.users (id) on delete cascade,
  function_key text not null,
  primary key (user_id, function_key)
);
select public.ensure_system_columns('me_function_preferences');
select public.ensure_table_guards('public.me_function_preferences', null, null);

-- The person calling, signed in and acting for themself.
create or replace function public.me_function_caller()
returns uuid language plpgsql stable security definer set search_path = public as $fn$
declare
  v_me uuid := auth.uid();
begin
  if v_me is null then
    perform public.refuse('DKN01', '{"reason": "not_signed_in"}'::jsonb, 'sign in to choose what your Me space shows');
  end if;
  if public.mcp_is_delegated() then
    perform public.refuse('DKN01', '{"reason": "assistant"}'::jsonb,
                          'an assistant does not choose what the person''s Me space shows');
  end if;
  return v_me;
end;
$fn$;
revoke execute on function public.me_function_caller() from public, anon, authenticated;

create or replace function public.my_me_functions_v1()
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_me uuid := public.me_function_caller();
begin
  return jsonb_build_object('hidden', coalesce((
    select jsonb_agg(p.function_key order by p.function_key) from public.me_function_preferences p
     where p.user_id = v_me and p.function_key = any (public.me_hideable_functions())), '[]'::jsonb));
end;
$fn$;
revoke execute on function public.my_me_functions_v1() from public, anon;
grant execute on function public.my_me_functions_v1() to authenticated;

create or replace function public.set_my_me_function_v1(p_function text, p_shown boolean)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_me uuid := public.me_function_caller();
begin
  if p_function is null or not (p_function = any (public.me_hideable_functions())) or p_shown is null then
    perform public.refuse('DKN02', '{"field": "function"}'::jsonb, 'not a function of the Me space that can be hidden');
  end if;
  if p_shown then
    delete from public.me_function_preferences p where p.user_id = v_me and p.function_key = p_function;
  else
    insert into public.me_function_preferences (user_id, function_key) values (v_me, p_function)
    on conflict (user_id, function_key) do nothing;
  end if;
  return public.my_me_functions_v1();
end;
$fn$;
revoke execute on function public.set_my_me_function_v1(text, boolean) from public, anon;
grant execute on function public.set_my_me_function_v1(text, boolean) to authenticated;

select public.set_deskilo_schema_version(1136);
