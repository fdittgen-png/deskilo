-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.whatsapp_groups_take_out_v1(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.whatsapp_groups_guard(p_workspace_id);
  return (select coalesce(jsonb_agg(jsonb_build_object('id', k.id, 'member_id', k.member_id, 'group', g.name, 'left', m.status = 'exited',
            -- the class, the course or the activity the person has no place in any more; empty when they left or the group is for others
            'place', case when m.status = 'active' then coalesce(
              (select v.name from public.services v where v.id = g.service_id),
              (select c.title from public.session_course_series c where c.id = g.course_series_id),
              (select a.label from public.service_categories a where a.id = g.category_id)) end) order by g.sort_order, g.name, k.id), '[]'::jsonb)
            from public.whatsapp_group_to_take_out(p_workspace_id) k
            join public.workspace_whatsapp_groups g on g.id = k.group_id
            join public.members m on m.id = k.member_id);
end;
$function$
