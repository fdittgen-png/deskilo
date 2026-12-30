-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_notice_drop_reason(p_n session_notices)
 RETURNS text
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_m public.members;
  v_s public.sessions;
  v_b public.session_bookings;
begin
  if not public.feature_effective(p_n.workspace_id, 'sessionNotices') then
    return 'feature_off';
  end if;
  select * into v_m from public.members m where m.workspace_id = p_n.workspace_id and m.id = p_n.member_id;
  if v_m.id is null or v_m.status <> 'active' or v_m.user_id is null then
    return 'no_recipient';
  end if;
  if p_n.kind = 'session_pass_ending' then
    return public.session_pass_ending_drop_reason(p_n);
  end if;
  if p_n.kind = 'session_teacher_account' then
    return case when exists (select 1 from public.session_practitioners p
                              where p.workspace_id = p_n.workspace_id and p.id = (p_n.facts ->> 'practitioner_id')::uuid
                                and p.member_id = p_n.member_id) is distinct from (p_n.facts ->> 'linked')::boolean
                  or exists (select 1 from public.session_notices n
                              where n.workspace_id = p_n.workspace_id and n.kind = p_n.kind and n.member_id = p_n.member_id
                                and n.facts ->> 'practitioner_id' = p_n.facts ->> 'practitioner_id' and n.revision > p_n.revision)
                then 'superseded' end;
  end if;
  if p_n.room_reservation_id is not null then
    return public.session_room_notice_drop_reason(p_n);
  end if;
  select * into v_s from public.sessions s where s.workspace_id = p_n.workspace_id and s.id = p_n.session_id;
  select * into v_b from public.session_bookings b where b.workspace_id = p_n.workspace_id and b.id = p_n.booking_id;
  if p_n.kind in ('session_booked_late', 'session_cancelled_late', 'session_below_minimum')
     and not exists (select 1 from public.session_practitioners p
                      join public.session_leaders l on l.practitioner_id = p.id and l.session_id = v_s.id
                      where p.workspace_id = p_n.workspace_id
                        and p.member_id = p_n.member_id and p.retired_at is null) then
    return 'no_recipient';
  end if;
  if p_n.kind = 'session_called_off' then
    if v_s.state <> 'cancelled' and v_b.state <> 'cancelled' then return 'superseded'; end if;
  elsif p_n.kind = 'session_moved' then
    if v_b.state = 'cancelled' or v_s.state <> 'scheduled' or p_n.occasion <> 'r' || v_s.revision then
      return 'superseded';
    end if;
    if v_s.starts_at <= public.business_now(p_n.workspace_id) then return 'lapsed'; end if;
  elsif p_n.kind = 'session_place_offered' then
    if v_b.state <> 'offered' or v_b.offered_until <= public.business_now(p_n.workspace_id) or v_s.state <> 'scheduled' then return 'superseded'; end if;
  elsif p_n.kind = 'session_booked'
        and exists (select 1 from public.session_join_requests r
                     where r.workspace_id = p_n.workspace_id and r.state = 'accepted'
                       and (r.booking_id = v_b.id or (r.enrolment_id is not null and r.enrolment_id = v_b.enrolment_id))) then
    return 'superseded';
  elsif p_n.kind in ('session_booked', 'session_booked_late') then
    if v_b.state <> 'booked' or v_s.state <> 'scheduled' then return 'superseded'; end if;
    if v_s.starts_at <= public.business_now(p_n.workspace_id) then return 'lapsed'; end if;
  elsif p_n.kind = 'session_cancelled_late' then
    if v_s.state <> 'scheduled' then return 'superseded'; end if;
    if v_s.starts_at <= public.business_now(p_n.workspace_id) then return 'lapsed'; end if;
  elsif p_n.kind = 'session_below_minimum' then
    if v_s.state <> 'cancelled' or v_s.state_reason is distinct from 'below_minimum' then return 'superseded'; end if;
  elsif p_n.kind = 'session_reminder' then
    if v_b.state <> 'booked' or v_s.state <> 'scheduled' or p_n.occasion <> public.session_reminder_occasion(v_s) then
      return 'superseded';
    end if;
    if v_s.starts_at <= public.business_now(p_n.workspace_id) then return 'lapsed'; end if;
  end if;
  if p_n.kind in ('session_booked', 'session_reminder', 'session_booked_late', 'session_cancelled_late',
                  'session_below_minimum')
     and exists (select 1 from public.session_notice_choices c
                  where c.workspace_id = p_n.workspace_id and c.member_id = p_n.member_id and c.kind = p_n.kind
                    and not c.enabled) then
    return 'declined';
  end if;
  return null;
end;
$function$
