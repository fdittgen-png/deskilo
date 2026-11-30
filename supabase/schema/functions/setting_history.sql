-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.setting_history(p_workspace uuid, p_key text)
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
             'scope', s.scope, 'workspace_id', s.workspace_id, 'key', s.key, 'value', s.value,
             'valid_from', s.valid_from, 'valid_to', s.valid_to, 'note', s.note, 'changed_by', s.changed_by)
           order by s.valid_from desc, s.created_datetime desc)
      from public.setting_values s
     where s.key = p_key
       and ((p_workspace is null and s.scope = 'platform')
         or (p_workspace is not null and s.scope = 'workspace' and s.workspace_id = p_workspace))), '[]'::jsonb);
end;
$function$
