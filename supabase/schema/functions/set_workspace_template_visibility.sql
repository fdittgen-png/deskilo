-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.set_workspace_template_visibility(p_template_id uuid, p_visibility text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not public.owns_workspace_template(p_template_id) then
    raise exception 'only the owner of a template changes who may see it';
  end if;
  if p_visibility not in ('private', 'shared', 'public') then
    raise exception 'unknown visibility %', p_visibility;
  end if;
  if exists (select 1 from public.workspace_templates t
              where t.id = p_template_id
                and array_position(array['private', 'shared', 'public'], p_visibility)
                    > array_position(array['private', 'shared', 'public'], t.visibility)) then
    perform public.require_feature((select t.owner_workspace_id from public.workspace_templates t where t.id = p_template_id),
                                   'workspaceLibrary');
  end if;
  update public.workspace_templates
     set visibility = p_visibility
   where id = p_template_id;
end $function$
