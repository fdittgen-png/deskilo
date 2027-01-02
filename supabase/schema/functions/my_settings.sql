-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.my_settings(p_workspace uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if auth.uid() is null then raise exception 'not authenticated'; end if;
  if p_workspace is not null and not public.is_member_of(p_workspace) and not public.is_platform_owner() then
    raise exception 'not a member of the workspace';
  end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'key', d.key, 'type', d.type, 'default_value', d.default_value,
             'min', d.min_value, 'max', d.max_value, 'unit', d.unit, 'group_key', d.group_key,
             'scopes', to_jsonb(d.scopes), 'edit_permission', d.edit_permission,
             'floor_value', d.floor_value, 'editable', d.editable, 'choices', d.choices,
             'source', d.source, 'note', d.note,
             'value', public.setting_value(p_workspace, d.key),
             'origin', public.setting_origin(p_workspace, d.key)) order by d.group_key, d.key)
      from public.setting_definitions d where not (public.look_call() and d.key like 'instance.%')), '[]'::jsonb);
end;
$function$
