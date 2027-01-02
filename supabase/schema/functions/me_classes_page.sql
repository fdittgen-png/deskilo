-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.me_classes_page(p_me uuid, p_from timestamp with time zone, p_to timestamp with time zone DEFAULT NULL::timestamp with time zone, p_workspace_id uuid DEFAULT NULL::uuid, p_direction text DEFAULT 'asc'::text, p_after_start timestamp with time zone DEFAULT NULL::timestamp with time zone, p_after_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_page_size int;
  v_max_days int;
  v_to timestamptz := p_to;
  v_rows jsonb;
  v_has_more boolean;
  v_asc boolean;
begin
  if p_from is null or p_direction is null or p_direction not in ('asc', 'desc')
     or (p_after_start is null) <> (p_after_id is null) then
    raise exception 'a window has a start, a direction asc or desc, and a cursor names both its start and its id'
      using errcode = 'DKN02', detail = 'sessions_page';
  end if;
  v_asc := p_direction = 'asc';

  -- The installation's personal-page settings, as the reservations page reads them: a missing registry row raises.
  v_page_size := (public.setting_value(null::uuid, 'personal.reservation_page_size') #>> '{}')::int;
  v_max_days := (public.setting_value(null::uuid, 'personal.reservation_max_window_days') #>> '{}')::int;
  if v_to is null then
    v_to := p_from + make_interval(days =>
      (public.setting_value(null::uuid, 'personal.reservation_window_days') #>> '{}')::int);
  end if;
  if v_to <= p_from or v_to - p_from > make_interval(days => v_max_days) then
    raise exception 'the window ends after it starts and spans at most % days', v_max_days
      using errcode = 'DKN02', detail = 'sessions_window';
  end if;

  select coalesce(jsonb_agg(to_jsonb(p) order by
           case when v_asc then p.starts_at end asc, case when v_asc then p.id end asc,
           case when not v_asc then p.starts_at end desc, case when not v_asc then p.id end desc), '[]'::jsonb)
    into v_rows
    from (
      select b.id, b.workspace_id, w.name as workspace_name, w.timezone, own.status in ('active', 'paused') as member, b.session_id, b.member_id,
             s.service_id, s.origin, coalesce(v.name, '') as service_name,
             -- who leads it, all of them for whoever books for anybody or runs the services; else who agreed to be shown
             coalesce(case when pr.public_consent or public.session_books_for_anyone(b.workspace_id) then pr.display_name end, '')
               as practitioner_name,
             public.session_leaders_json(s.id, not public.session_books_for_anyone(b.workspace_id)) as leaders,
             coalesce(r.name, '') as room_name,
             s.starts_at, s.ends_at, b.state, b.waiting_position, b.offered_until, b.cancel_deadline,
             -- the window of session_check_in_me_v1: none while the business checks people in at the door only, from
             -- the self check-in minutes before the start until the end
             case when own.status = 'active' then (s.state = 'scheduled' and b.state in ('booked', 'held')
               and public.session_setting_minutes(b.workspace_id, 'sessions.self_check_in_minutes') <> make_interval()
               and public.business_now(s.workspace_id) >= s.starts_at - public.session_setting_minutes(b.workspace_id, 'sessions.self_check_in_minutes')
               and public.business_now(s.workspace_id) <= s.ends_at) else false end
               as can_check_in
        from public.me_class_members(p_me) own
        join public.session_bookings b on b.member_id = own.id and b.workspace_id = own.workspace_id
        join public.sessions s on s.id = b.session_id and s.workspace_id = b.workspace_id
        join public.workspaces w on w.id = b.workspace_id
        left join public.services v on v.id = s.service_id and v.workspace_id = s.workspace_id
        left join public.session_practitioners pr on pr.id = s.practitioner_id and pr.workspace_id = s.workspace_id
        left join public.session_rooms r on r.id = s.room_id and r.workspace_id = s.workspace_id
       where (p_workspace_id is null or b.workspace_id = p_workspace_id)
         and s.starts_at < v_to and s.ends_at > p_from
         and (p_after_start is null
              or (v_asc and (s.starts_at, b.id) > (p_after_start, p_after_id))
              or (not v_asc and (s.starts_at, b.id) < (p_after_start, p_after_id)))
       order by case when v_asc then s.starts_at end asc, case when v_asc then b.id end asc,
                case when not v_asc then s.starts_at end desc, case when not v_asc then b.id end desc
       limit v_page_size + 1) p;

  -- One row past the page says there is more; it is not returned.
  v_has_more := jsonb_array_length(v_rows) > v_page_size;
  if v_has_more then
    select coalesce(jsonb_agg(e order by n), '[]'::jsonb) into v_rows
      from jsonb_array_elements(v_rows) with ordinality t(e, n)
     where n <= v_page_size;
  end if;
  return jsonb_build_object(
    'schema_version', 1,
    'items', v_rows,
    'has_more', v_has_more,
    'next', case when v_has_more then jsonb_build_object(
                   'after_start', v_rows -> (v_page_size - 1) -> 'starts_at',
                   'after_id', v_rows -> (v_page_size - 1) -> 'id')
                 else null end);
end;
$function$
