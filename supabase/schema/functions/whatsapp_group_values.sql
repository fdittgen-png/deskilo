-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.whatsapp_group_values(p_group workspace_whatsapp_groups)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
select jsonb_build_object('name', p_group.name, 'purpose', p_group.purpose, 'link', p_group.link, 'in_use', p_group.in_use,
    'audience', jsonb_build_object('kind', p_group.audience) || case p_group.audience
      when 'everybody' then '{}'::jsonb
      when 'roles' then jsonb_build_object('roles', (
        select coalesce(jsonb_agg(x.r order by x.r collate "C"), '[]'::jsonb)
          from (select unnest(p_group.base_roles) as r
                union select gr.role_id::text from public.workspace_whatsapp_group_roles gr where gr.group_id = p_group.id) x))
      else jsonb_build_object('id', coalesce(p_group.category_id, p_group.service_id, p_group.course_series_id, p_group.site_id)) end)
$function$
