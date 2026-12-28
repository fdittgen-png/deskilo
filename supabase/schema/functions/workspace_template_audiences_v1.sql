-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.workspace_template_audiences_v1(p_template_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_owner uuid; v_linked uuid[];
begin
  if not public.owns_workspace_template(p_template_id) then
    raise exception 'only the owner of a configuration sees who it is shared with' using errcode = 'DKN01';
  end if;
  select t.owner_workspace_id into v_owner from public.workspace_templates t where t.id = p_template_id;
  v_linked := array(select public.template_linked_businesses(v_owner));
  return jsonb_build_object(
    'given', coalesce((
      select jsonb_agg(jsonb_build_object('id', a.id, 'kind', case when a.organisation_id is null then 'business' else 'organisation' end,
               'name', coalesce(w.name, o.name),
               'holds', case when a.organisation_id is null then a.target_workspace_id = any (v_linked)
                             else exists (select 1 from public.workspaces h where h.id = v_owner and h.organisation_id = a.organisation_id) end)
             order by a.organisation_id is null, lower(coalesce(w.name, o.name)), a.id)
        from public.workspace_template_audiences a
        left join public.workspaces w on w.id = a.target_workspace_id
        left join public.organisations o on o.id = a.organisation_id
       where a.template_id = p_template_id), '[]'::jsonb),
    'businesses', coalesce((
      select jsonb_agg(jsonb_build_object('id', w.id, 'name', w.name) order by lower(w.name), w.id)
        from public.workspaces w
       where w.id = any (v_linked)
         and not exists (select 1 from public.workspace_template_audiences a where a.template_id = p_template_id and a.target_workspace_id = w.id)), '[]'::jsonb),
    'organisation', (
      select jsonb_build_object('id', o.id, 'name', o.name)
        from public.workspaces w join public.organisations o on o.id = w.organisation_id
       where w.id = v_owner
         and not exists (select 1 from public.workspace_template_audiences a where a.template_id = p_template_id and a.organisation_id = o.id)));
end;
$function$
