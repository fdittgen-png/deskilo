-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one new table; three new functions)
--
-- #4735 -- the features of the person's own layer are the installation's decision, and the installation now says it:
--   * `installation_feature_keys()`: the flags decided for the whole installation rather than per business: the
--     person's own shell (personalShell) and the person's own calendar (meCalendar).
--   * `installation_features`: the operator's choice for each, when they made one.
--   * `installation_features_v1()`: each of those flags, on or off: the operator's choice, or the registry's default
--     (feature_registry_entries) while they made none. Any signed-in person reads it: it says what the app shows,
--     nothing of anyone.
--   * `set_installation_feature_v1(p_key, p_on)`: the platform owner switches one, signed in and acting for themself.

create or replace function public.installation_feature_keys()
returns text[] language sql immutable set search_path = public as $fn$
  select array['personalShell', 'meCalendar']::text[];
$fn$;
revoke execute on function public.installation_feature_keys() from public, anon, authenticated;

create table if not exists public.installation_features (
  feature_key text primary key references public.feature_registry_entries (feature_key) on delete cascade,
  enabled boolean not null
);
select public.ensure_system_columns('installation_features');
select public.ensure_table_guards('public.installation_features', null, null);

create or replace function public.installation_features_v1()
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
begin
  if auth.uid() is null then
    perform public.refuse('DKN01', null, 'sign in to read the installation''s features');
  end if;
  return (
    select coalesce(jsonb_object_agg(r.feature_key, coalesce(c.enabled, r.default_on) order by r.feature_key), '{}'::jsonb)
      from public.feature_registry_entries r
      left join public.installation_features c on c.feature_key = r.feature_key
     where r.feature_key = any (public.installation_feature_keys()));
end;
$fn$;
revoke execute on function public.installation_features_v1() from public, anon;
grant execute on function public.installation_features_v1() to authenticated;

create or replace function public.set_installation_feature_v1(p_key text, p_on boolean)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
begin
  if public.mcp_is_delegated() or not public.is_platform_owner() then
    perform public.refuse('DKN01', null, 'only the platform owner switches the installation''s features');
  end if;
  if p_key is null or not (p_key = any (public.installation_feature_keys())) or p_on is null then
    raise exception 'not a feature of the installation' using errcode = 'DKN02', detail = 'installation_feature';
  end if;
  insert into public.installation_features as f (feature_key, enabled) values (p_key, p_on)
  on conflict (feature_key) do update set enabled = excluded.enabled;
  return public.installation_features_v1();
end;
$fn$;
revoke execute on function public.set_installation_feature_v1(text, boolean) from public, anon;
grant execute on function public.set_installation_feature_v1(text, boolean) to authenticated;

select public.set_deskilo_schema_version(1133);
