-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.newer_workspace_templates_v1(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if auth.uid() is null or not public.has_permission(p_workspace_id, 'manageConfiguration') then
    raise exception 'only someone who configures this workspace sees the versions it uses' using errcode = 'DKN01';
  end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object('template_id', q.id, 'name', q.name, 'used_version', q.used, 'version', q.version)
                     order by lower(q.name), q.id)
      from (select t.id, t.template_version as version, u.template_version as used,
                   (public.workspace_template_read(t.id, p_workspace_id)).name as name
              from (select distinct on (a.template_id) a.template_id, a.template_version
                      from public.workspace_template_applications a
                     where a.workspace_id = p_workspace_id and a.template_id is not null
                     order by a.template_id, a.applied_at desc, a.template_version desc) u
              join public.workspace_templates t on t.id = u.template_id and t.template_version > u.template_version
             where public.workspace_template_readable(t.id)) q), '[]'::jsonb);
end;
$function$
