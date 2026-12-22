-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (five functions answer as before from fewer reads: signatures, answers, refusals and who may call them are unchanged;
-- one new helper)
--
-- A check of one feature reads the row of that feature and one row for each parent, by the key of
-- feature_registry_entries. Until now each check built the document of every feature, several times over, and every
-- check of a right pays a check of a feature.
--   * feature_registry() stays for the readers that need the whole list. It runs with the caller's rights, so the rows
--     read here are the rows the caller read through it: the same grants and the same policies decide.
--   * The list of every feature of a business builds the document once.
--   * The time zone of a business is tried as a setting before the server's list of zones is read, which opens every
--     zone file of the server.
-- What an app of the last release does after the change: the same as before.

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if p_def is null or (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then return null; end if;
  return replace(p_def, p_old, p_new);
end;
$f$;
revoke execute on function pg_temp.anchor_replace(text, text, text) from public, anon;

-- restates 0437
create or replace function public.feature_raw(p_flags jsonb, p_key text)
returns boolean language sql stable set search_path = public as $fn$
  select case
    when jsonb_typeof(coalesce(p_flags, '{}'::jsonb) -> p_key) = 'boolean'
      then (p_flags -> p_key)::boolean
    else coalesce((select e.default_on and e.core from public.feature_registry_entries e where e.feature_key = p_key), false)
  end;
$fn$;
revoke execute on function public.feature_raw(jsonb, text) from public, anon;
grant execute on function public.feature_raw(jsonb, text) to authenticated;

-- The document is read once, and each feature answers from it by the rule of feature_raw.
-- restates 0227
create or replace function public.resolved_feature_flags(p_flags jsonb)
returns jsonb language sql stable set search_path = public as $fn$
  with registry as materialized (select public.feature_registry() as features)
  select coalesce(jsonb_object_agg(f.key,
           case when jsonb_typeof(p_flags -> f.key) = 'boolean' then (p_flags -> f.key)::boolean
                else coalesce((f.value ->> 'default')::boolean and (f.value ->> 'core')::boolean, false) end), '{}'::jsonb)
         || coalesce((select jsonb_object_agg(e.key, e.value)
                        from registry r cross join jsonb_each(coalesce(p_flags, '{}'::jsonb)) e
                       where not r.features ? e.key
                         and jsonb_typeof(e.value) = 'boolean'), '{}'::jsonb)
    from registry r cross join lateral jsonb_each(r.features) f;
$fn$;
revoke execute on function public.resolved_feature_flags(jsonb) from public, anon;
grant execute on function public.resolved_feature_flags(jsonb) to authenticated;

-- Whether p_name is a time zone of the server in exactly this spelling. The server takes a zone in any spelling and
-- gives back its own, so the two are compared. The function carries a setting of its own for the zone: what it tries
-- ends with it, and the caller's zone is untouched.
create function public.time_zone_name_exact(p_name text)
returns boolean language plpgsql set search_path = public set timezone = 'UTC' as $fn$
begin
  perform set_config('TimeZone', p_name, true);
  return current_setting('TimeZone') = p_name;
exception when invalid_parameter_value then
  return false;
end;
$fn$;
-- The check of a business's zone runs with the rights of whoever writes the business: an owner, or the server.
revoke execute on function public.time_zone_name_exact(text) from public, anon;
grant execute on function public.time_zone_name_exact(text) to authenticated, service_role;

do $patch$
declare
  v_def text;
begin
  -- one row for the feature, one for each parent
  v_def := pg_get_functiondef('public.feature_effective_in(jsonb, text)'::regprocedure);
  v_def := pg_temp.anchor_replace(v_def, $o$  v_registry jsonb := public.feature_registry();
$o$, $n$  v_parent text;
  v_default boolean;
  v_on boolean;
$n$);
  v_def := pg_temp.anchor_replace(v_def, $o$  -- An unknown key is off: a gate must never open on a typo.
  if not v_registry ? p_key then
    return false;
  end if;
  while v_key is not null loop
    if not public.feature_raw(p_flags, v_key) then
      return false;
    end if;
    v_key := v_registry -> v_key ->> 'parent';
$o$, $n$  while v_key is not null loop
    select e.parent, e.default_on and e.core into v_parent, v_default
      from public.feature_registry_entries e where e.feature_key = v_key;
    -- An unknown key is off: a gate must never open on a typo. A parent without a row follows what is stored for it.
    -- A session that may read no row at all, an assistant's, cannot tell a typo from a feature: it follows what is stored.
    if not found and v_depth = 0 and exists (select 1 from public.feature_registry_entries) then
      return false;
    end if;
    -- the rule of feature_raw, on the row already read
    v_on := case when jsonb_typeof(p_flags -> v_key) = 'boolean' then (p_flags -> v_key)::boolean
                 else coalesce(v_default, false) end;
    if not v_on then
      return false;
    end if;
    v_key := v_parent;
$n$);
  if v_def is null then raise exception '1276: an anchor of feature_effective_in is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;

  v_def := pg_temp.anchor_replace(pg_get_functiondef('public.feature_available_in(text, text)'::regprocedure),
    $o$  v_countries jsonb := public.feature_registry() -> p_key -> 'countries';$o$,
    $n$  v_countries jsonb := (select to_jsonb(e.countries) from public.feature_registry_entries e where e.feature_key = p_key);$n$);
  if v_def is null then raise exception '1276: the anchor of feature_available_in is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;

  -- Only a name of letters, / and _ is tried: digits and signs could state an offset, which the setting takes and the
  -- list does not hold. A name the short way does not confirm is still looked up in the list, which has the last word.
  v_def := pg_temp.anchor_replace(pg_get_functiondef('public.validate_workspace_timezone()'::regprocedure),
    $o$begin
  if not exists ($o$,
    $n$begin
  if new.timezone ~ '^[A-Za-z_/]+$' and public.time_zone_name_exact(new.timezone) then
    return new;
  end if;
  if not exists ($n$);
  if v_def is null then raise exception '1276: the anchor of validate_workspace_timezone is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;
end;
$patch$;

select public.set_deskilo_schema_version(1276);
