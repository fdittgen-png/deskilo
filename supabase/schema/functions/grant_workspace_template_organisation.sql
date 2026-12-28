-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.grant_workspace_template_organisation(p_template_id uuid, p_organisation_id uuid)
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
  if not exists (select 1 from public.workspaces w where w.id = v_owner and w.organisation_id = p_organisation_id) then
    raise exception 'unknown organisation' using errcode = 'DKN02', detail = 'organisation';
  end if;
  insert into public.workspace_template_audiences (template_id, organisation_id) values (p_template_id, p_organisation_id)
  on conflict (template_id, organisation_id) do update set organisation_id = excluded.organisation_id
  returning id into v_id;
  return v_id;
end;
$function$
