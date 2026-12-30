-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.class_feed_v1(p_workspace uuid DEFAULT NULL::uuid, p_offset integer DEFAULT 0, p_booking uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  actor uuid := public.class_account_v1();
  result jsonb;
begin
  if p_workspace is not null then perform public.session_timetable_guard(p_workspace); end if;
  select jsonb_build_object(
    'enabled',exists(select from public.class_public_workspaces where workspace_id=p_workspace),
    'configure',p_workspace is not null and public.has_permission(p_workspace,'workspaceSettings'),
    'teachers',coalesce((select jsonb_agg(jsonb_build_object('id',p.id,'workspace',w.id,'name',w.name,
        'enabled',exists(select from public.class_teacher_opt_ins t where t.practitioner_id=p.id and t.account_id=actor and t.member_id=m.id)))
      from public.session_practitioners p join public.members m on m.id=p.member_id join public.workspaces w on w.id=p.workspace_id
      where p_booking is null and p_workspace is null and m.user_id=actor and m.status='active' and p.retired_at is null and public.feature_effective(w.id,'sessions')),'[]'),
    'items',coalesce((select jsonb_agg(item order by starts_at,id) from (
      select s.starts_at,s.id,jsonb_build_object('id',s.id,'workspace',s.workspace_id,'name',w.name,'service',v.name,
        'teacher',case when p_workspace is not null or p.public_consent then p.display_name end,
        'service_id',v.id,'level',nullif(btrim(v.level),''),'time_zone',w.timezone,
        'practitioner',case when p_workspace is not null or p.public_consent then p.id end,
        'leaders',public.session_leaders_json(s.id,p_workspace is null),
        'start',s.starts_at,'end',s.ends_at,'capacity',s.capacity,'price',s.offered_price_minor,'currency',s.currency,
        'left',greatest(0,s.capacity-public.session_places_taken(s.id)),
        'booking',mine.id,'deadline',mine.cancel_deadline,'state',mine.state,
        'public',public.class_open_v1(s),'audience',case when p_workspace is not null then coalesce(l.audience,'off') end) item
      from public.sessions s join public.workspaces w on w.id=s.workspace_id join public.services v on v.id=s.service_id
      join public.session_practitioners p on p.id=s.practitioner_id
      left join public.class_listings l on l.session_id=s.id and l.service_id=s.service_id and l.practitioner_id=s.practitioner_id
      left join lateral (select b.* from public.session_bookings b join public.members m on m.id=b.member_id
        where b.session_id=s.id and b.state in ('booked','held','offered','waiting')
          and (m.user_id=actor or m.id=(select public.class_guest_of(s.workspace_id,actor)))
        limit 1) mine on true
      where (p_booking is null or mine.id=p_booking) and s.state='scheduled' and s.starts_at>public.business_now(s.workspace_id) and v.offered_as='class'
        and (s.workspace_id=p_workspace or (p_workspace is null and (public.class_visible_v1(s)
          or (mine.id is not null and public.feature_effective(s.workspace_id,'sessions')))))
      order by s.starts_at,s.id limit 51 offset greatest(0,p_offset)
    ) q),'[]')) into result;
  return result;
end $function$
