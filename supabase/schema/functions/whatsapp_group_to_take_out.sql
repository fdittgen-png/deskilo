-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.whatsapp_group_to_take_out(p_workspace_id uuid)
 RETURNS SETOF workspace_whatsapp_group_marks
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
select k.* from public.workspace_whatsapp_group_marks k
    join public.workspace_whatsapp_groups g on g.id = k.group_id
    join public.members m on m.id = k.member_id
    -- who books week by week is in no class between two bookings
    cross join lateral (select g.audience in ('activity', 'class', 'course') as by_dates, public.business_now(p_workspace_id) - make_interval(days => 14) as lately) l
   where k.workspace_id = p_workspace_id and k.joined_at is not null
     and case m.status
       when 'exited' then k.left_at > now() - make_interval(days => 90)
       when 'active' then
         m.user_id is not null
         -- what the group was for is deleted: it is for nobody until somebody says for whom, and nobody is to be taken out for that
         and (g.audience in ('everybody', 'roles') or coalesce(g.category_id, g.service_id, g.course_series_id, g.site_id) is not null)
         and not public.whatsapp_group_is_for_since(g, m, case when l.by_dates then l.lately else public.business_now(p_workspace_id) end)
         and (not l.by_dates or coalesce((g.value_changes #>> '{audience,at}')::timestamptz, '-infinity') <= l.lately)
       else false end
$function$
