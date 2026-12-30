-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.whatsapp_group_is_for_since(p_group workspace_whatsapp_groups, p_member members, p_since timestamp with time zone)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
select coalesce(p_member.workspace_id = p_group.workspace_id and p_member.status = 'active' and p_member.user_id is not null, false)
     and case p_group.audience
    when 'everybody' then true
    when 'roles' then
         ('owner' = any (p_group.base_roles) and p_member.is_owner)
      or ('co_owner' = any (p_group.base_roles) and p_member.co_owner = 'active')
      or ('admin' = any (p_group.base_roles) and p_member.is_admin)
      or ('member' = any (p_group.base_roles) and not p_member.is_owner and p_member.co_owner is distinct from 'active' and not p_member.is_admin)
      or (public.feature_effective(p_group.workspace_id, 'customRoles') and exists (
            select 1 from public.workspace_whatsapp_group_roles gr
              join public.workspace_roles r on r.id = gr.role_id and r.active
              join public.workspace_role_members rm on rm.role_id = r.id and rm.member_id = p_member.id
             where gr.group_id = p_group.id))
    when 'site' then coalesce(p_member.home_site_id = p_group.site_id, false)
    else exists (
      select 1 from public.sessions s join public.services v on v.id = s.service_id
        -- a date, a place or an enrolment that was given up after p_since still counts: its row was changed then
        cross join lateral (select p_since < public.business_now(p_group.workspace_id) as looks_back, public.workspace_was_dated(p_group.workspace_id) as dated) l
       where s.workspace_id = p_group.workspace_id and s.ends_at > p_since
         and (s.state in ('draft', 'scheduled', 'completed') or (l.looks_back and (l.dated or s.modified_datetime > p_since)))
         and case p_group.audience when 'class' then s.service_id = p_group.service_id
                                   when 'course' then s.course_series_id = p_group.course_series_id
                                   else v.category_id = p_group.category_id end
         and (public.session_leads(s.id, p_member.id)
              -- a place, not a wish for one: neither the waiting list, nor an offered or unpaid place, nor a cancelled one
              or exists (select 1 from public.session_bookings b where b.session_id = s.id and b.member_id = p_member.id
                            and (b.state in ('booked', 'attended', 'no_show') or (l.looks_back and case when l.dated then coalesce(b.cancelled_at, 'infinity') else b.modified_datetime end > p_since)))
              or exists (select 1 from public.session_enrolments e where e.course_series_id = s.course_series_id and e.member_id = p_member.id
                            and (e.state = 'active' or (l.looks_back and case when l.dated then coalesce(e.cancelled_at, 'infinity') else e.modified_datetime end > p_since))))) end
$function$
