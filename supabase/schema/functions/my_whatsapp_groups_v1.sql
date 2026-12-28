-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.my_whatsapp_groups_v1(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
select coalesce(jsonb_agg(jsonb_build_object('id', g.id, 'name', g.name, 'purpose', g.purpose, 'link', g.link, 'link_version', g.link_version,
           'open_to_everybody', g.audience = 'everybody',
           'for', case when g.audience in ('activity', 'class', 'course', 'site') then
             jsonb_build_object('kind', g.audience, 'id', coalesce(g.category_id, g.service_id, g.course_series_id, g.site_id)) end,
           'joined', k.joined_at is not null, 'broken', coalesce(k.broken_version = g.link_version, false)) order by g.sort_order, g.name, g.id), '[]'::jsonb)
    from public.whatsapp_group_mine(p_workspace_id) g
    left join (public.workspace_whatsapp_group_marks k join public.members m on m.id = k.member_id and m.user_id = auth.uid()) on k.group_id = g.id
$function$
