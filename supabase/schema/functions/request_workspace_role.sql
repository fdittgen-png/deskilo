-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.request_workspace_role(p_workspace_id uuid, p_key text, p_permissions text[], p_names jsonb DEFAULT '{}'::jsonb, p_sort_order integer DEFAULT 0, p_active boolean DEFAULT true)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_rights text[];
  v_locale text;
begin
  if auth.uid() is null or not public.is_owner_of(p_workspace_id) then
    raise exception 'only an owner defines the roles of a workspace' using errcode = 'DKN01';
  end if;
  if not public.feature_effective(p_workspace_id, 'customRoles') then
    raise exception 'custom roles are off in this workspace' using errcode = 'DKG01', detail = '{"feature": "customRoles"}';
  end if;
  if p_key !~ '^[a-z][a-z0-9_]{1,30}$' then
    raise exception 'a role key is lower-case letters, digits and underscores' using errcode = 'DKN02', detail = 'role_key';
  end if;
  if p_key in ('owner', 'co_owner', 'admin', 'member') then
    raise exception 'the built-in roles are not redefined here' using errcode = 'DKN02', detail = 'role_key';
  end if;
  v_rights := public.known_rights(to_jsonb(coalesce(p_permissions, '{}'::text[])));
  for v_locale in select jsonb_object_keys(coalesce(p_names, '{}'::jsonb)) loop
    if v_locale not in ('en','fr','de','es','it') then
      raise exception 'unsupported locale %', v_locale using errcode = 'DKN02', detail = 'role_names';
    end if;
    if jsonb_typeof(p_names->v_locale) <> 'string'
       or btrim(p_names->>v_locale) = '' then
      raise exception 'the name for % is empty', v_locale using errcode = 'DKN02', detail = 'role_names';
    end if;
  end loop;
  return public.own_role_change(p_workspace_id, (public.my_active_member(p_workspace_id)).id, p_key,
    v_rights, coalesce(p_names, '{}'::jsonb), coalesce(p_sort_order, 0), coalesce(p_active, true), false);
end
$function$
