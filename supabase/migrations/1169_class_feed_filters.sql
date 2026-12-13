-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (class_feed_v1 restated: four keys more on each class; nothing else changes)
--
-- #3634 (studio S5) -- the class directory in Me narrows its classes by service, practitioner and level, and the booking
-- confirmation names the business's time zone. Each class of class_feed_v1 now also says:
--   * service_id    -- the service it is a session of (a filter keys on it, never on the service's name);
--   * level         -- the service's level (services.level, 1065), null when the service names none;
--   * practitioner  -- the practitioner's id, only where the teacher's name is shown (the same rule as 'teacher');
--   * time_zone     -- the business's time zone (workspaces.timezone), in which its times are said.
-- An app of the last release reads the keys it knows and leaves these four unread: it lists and books as before.

create or replace function public.class_feed_v1(p_workspace uuid default null,p_offset int default 0,p_booking uuid default null)
returns jsonb language plpgsql stable security definer set search_path = public as $$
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
        'start',s.starts_at,'end',s.ends_at,'capacity',s.capacity,'price',s.offered_price_minor,'currency',s.currency,
        'left',greatest(0,s.capacity-(select count(*) from public.session_bookings b where b.session_id=s.id and b.state in ('booked','held','offered'))),
        'booking',mine.id,'deadline',mine.cancel_deadline,'state',mine.state,
        'public',public.class_open_v1(s),'audience',case when p_workspace is not null then coalesce(l.audience,'off') end) item
      from public.sessions s join public.workspaces w on w.id=s.workspace_id join public.services v on v.id=s.service_id
      join public.session_practitioners p on p.id=s.practitioner_id
      left join public.class_listings l on l.session_id=s.id and l.service_id=s.service_id and l.practitioner_id=s.practitioner_id
      left join lateral (select b.* from public.session_bookings b join public.members m on m.id=b.member_id
        left join public.class_guest_keys g on g.member_id=m.id and m.user_id is null and m.status='exited'
        where b.session_id=s.id and b.state in ('booked','held','offered','waiting') and (m.user_id=actor or g.account_id=actor)
        limit 1) mine on true
      where (p_booking is null or mine.id=p_booking) and s.state='scheduled' and s.starts_at>now() and v.offered_as='class'
        and (s.workspace_id=p_workspace or (p_workspace is null and (public.class_visible_v1(s)
          or (mine.id is not null and public.feature_effective(s.workspace_id,'sessions')))))
      order by s.starts_at,s.id limit 51 offset greatest(0,p_offset)
    ) q),'[]')) into result;
  return result;
end $$;
-- the grants 1153 gave, said again where the function is restated
revoke execute on function public.class_feed_v1(uuid,int,uuid) from public, anon;
grant execute on function public.class_feed_v1(uuid,int,uuid) to authenticated;

select public.set_deskilo_schema_version(1169);
