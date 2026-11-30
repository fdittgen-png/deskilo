-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.rename_administrator_role(p_workspace_id uuid, p_names jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_locale text;
begin
  if auth.uid() is null or not public.is_owner_of(p_workspace_id) then
    raise exception 'only an owner defines the roles of a workspace';
  end if;
  if p_names is null or jsonb_typeof(p_names) <> 'object'
     or p_names = '{}'::jsonb then
    raise exception 'the Administrator needs a name';
  end if;
  for v_locale in select jsonb_object_keys(p_names) loop
    if v_locale not in ('en', 'fr', 'de', 'es', 'it') then
      raise exception 'unsupported locale %', v_locale;
    end if;
    if jsonb_typeof(p_names->v_locale) <> 'string'
       or btrim(p_names->>v_locale) = '' then
      raise exception 'the name for % is empty', v_locale;
    end if;
  end loop;
  perform public.ensure_administrator_role(p_workspace_id);
  update public.workspace_roles set names = p_names
   where workspace_id = p_workspace_id and builtin;
end $function$
