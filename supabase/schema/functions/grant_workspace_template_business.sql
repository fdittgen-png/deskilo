-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.grant_workspace_template_business(p_template_id uuid, p_workspace_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_owner uuid; v_id uuid;
begin
  if not public.owns_workspace_template(p_template_id) then
    raise exception 'only the owner of a configuration shares it' using errcode = 'DKN01';
  end if;
  select t.owner_workspace_id into v_owner from public.workspace_templates t where t.id = p_template_id;
  perform public.require_feature(v_owner, 'workspaceLibrary');
  if not exists (select 1 from public.template_linked_businesses(v_owner) l where l = p_workspace_id) then
    raise exception 'unknown business' using errcode = 'DKN02', detail = 'business';
  end if;
  insert into public.workspace_template_audiences (template_id, target_workspace_id) values (p_template_id, p_workspace_id)
  on conflict (template_id, target_workspace_id) do update set target_workspace_id = excluded.target_workspace_id
  returning id into v_id;
  return v_id;
end;
$function$
