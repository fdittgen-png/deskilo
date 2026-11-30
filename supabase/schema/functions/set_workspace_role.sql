-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.set_workspace_role(p_workspace_id uuid, p_key text, p_permissions text[], p_names jsonb DEFAULT '{}'::jsonb, p_sort_order integer DEFAULT 0, p_active boolean DEFAULT true)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_id uuid;
  v_perm text;
  v_locale text;
begin
  if auth.uid() is null or not public.is_owner_of(p_workspace_id) then
    raise exception 'only an owner defines the roles of a workspace';
  end if;
  if not public.feature_effective(p_workspace_id, 'customRoles') then
    raise exception 'custom roles are off in this workspace';
  end if;
  if p_key !~ '^[a-z][a-z0-9_]{1,30}$' then
    raise exception 'a role key is lower-case letters, digits and underscores';
  end if;
  if p_key in ('owner', 'co_owner', 'admin', 'member') then
    raise exception 'the built-in roles are not redefined here';
  end if;
  foreach v_perm in array coalesce(p_permissions, '{}'::text[]) loop
    if not (v_perm = any(public.role_permission_catalog())) then
      raise exception 'unknown permission %', v_perm;
    end if;
  end loop;
  for v_locale in select jsonb_object_keys(coalesce(p_names, '{}'::jsonb)) loop
    if v_locale not in ('en','fr','de','es','it') then
      raise exception 'unsupported locale %', v_locale;
    end if;
    if jsonb_typeof(p_names->v_locale) <> 'string'
       or btrim(p_names->>v_locale) = '' then
      raise exception 'the name for % is empty', v_locale;
    end if;
  end loop;

  insert into public.workspace_roles
    (workspace_id, key, permissions, names, sort_order, active)
  values (p_workspace_id, p_key, coalesce(p_permissions, '{}'::text[]),
          coalesce(p_names, '{}'::jsonb), coalesce(p_sort_order, 0),
          coalesce(p_active, true))
  on conflict (workspace_id, key) do update
    set permissions = excluded.permissions,
        names = excluded.names,
        sort_order = excluded.sort_order,
        active = excluded.active
  returning id into v_id;
  return v_id;
end $function$
