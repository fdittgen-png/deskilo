-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (the two answers carry one new key, leaders, beside the old ones: an app of the last release leaves it unread)
--
-- A person's own classes and the classes the desk books a client into name everybody who leads them.
--
--   * my_sessions_page_v1: leaders beside practitioner_name. Whoever books for anybody or runs the services reads all of
--     them, any other person those who agreed to be shown, as the class card names them.
--   * session_book_for_client_options_v2: leaders beside practitioner, all of them: only whoever books for anybody reads
--     the classes there.

-- restates 1196: 4 of 93 lines change
CREATE OR REPLACE FUNCTION public.my_sessions_page_v1(p_from timestamp with time zone, p_to timestamp with time zone DEFAULT NULL::timestamp with time zone, p_workspace_id uuid DEFAULT NULL::uuid, p_direction text DEFAULT 'asc'::text, p_after_start timestamp with time zone DEFAULT NULL::timestamp with time zone, p_after_id uuid DEFAULT NULL::uuid)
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
  if auth.uid() is null then
    raise exception 'sign in to read your sessions' using errcode = 'DKN01', detail = 'not_signed_in';
  end if;
  if public.mcp_is_delegated() then
    raise exception 'an assistant does not read the person''s sessions' using errcode = 'DKN01', detail = 'assistant';
  end if;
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
      select b.id, b.workspace_id, w.name as workspace_name, b.session_id, b.member_id,
             s.service_id, s.origin, coalesce(v.name, '') as service_name,
             coalesce(pr.display_name, '') as practitioner_name,
             -- everybody who leads it for whoever books for anybody or runs the services; else who agreed to be shown
             public.session_leaders_json(s.id, not public.session_books_for_anyone(b.workspace_id)) as leaders,
             coalesce(r.name, '') as room_name,
             s.starts_at, s.ends_at, b.state, b.waiting_position, b.offered_until, b.cancel_deadline,
             -- the window of session_check_in_me_v1: none while the business checks people in at the door only, from
             -- the self check-in minutes before the start until the end
             (s.state = 'scheduled' and b.state in ('booked', 'held')
               and public.session_setting_minutes(b.workspace_id, 'sessions.self_check_in_minutes') <> make_interval()
               and now() >= s.starts_at - public.session_setting_minutes(b.workspace_id, 'sessions.self_check_in_minutes')
               and now() <= s.ends_at)
               as can_check_in
        from public.session_bookings b
        join public.members m on m.id = b.member_id and m.workspace_id = b.workspace_id
        join public.sessions s on s.id = b.session_id and s.workspace_id = b.workspace_id
        join public.workspaces w on w.id = b.workspace_id
        left join public.services v on v.id = s.service_id and v.workspace_id = s.workspace_id
        left join public.session_practitioners pr on pr.id = s.practitioner_id and pr.workspace_id = s.workspace_id
        left join public.session_rooms r on r.id = s.room_id and r.workspace_id = s.workspace_id
       where m.user_id = auth.uid()
         and public.feature_effective(b.workspace_id, 'sessions')
         and (p_workspace_id is null or b.workspace_id = p_workspace_id)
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
$function$;

-- restates 1311
CREATE OR REPLACE FUNCTION public.session_book_for_client_options_v2(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_any boolean := public.session_books_for_anyone(p_workspace_id);
begin
  if not public.feature_effective(p_workspace_id, 'sessions') or public.mcp_is_delegated()
     or not (v_any or public.has_permission(p_workspace_id, 'bookOwnAppointments')) then
    perform public.refuse('DKN01', null, 'booking for a client is not allowed');
  end if;
  return jsonb_build_object(
    'appointments', case when public.feature_effective(p_workspace_id, 'sessionAppointments')
                         then public.session_book_for_client_options_v1(p_workspace_id) else '[]'::jsonb end,
    'classes', case when not v_any then '[]'::jsonb else coalesce((
      select jsonb_agg(jsonb_build_object('id', sv.id, 'name', sv.name, 'dates', coalesce((
               select jsonb_agg(jsonb_build_object('session_id', s.id, 'starts_at', s.starts_at, 'ends_at', s.ends_at,
                        'practitioner', (select p.display_name from public.session_practitioners p where p.id = s.practitioner_id),
                        'leaders', public.session_leaders_json(s.id),
                        'capacity', s.capacity, 'taken', public.session_places_taken(s.id)) order by s.starts_at, s.id)
                 from public.sessions s
                where s.workspace_id = p_workspace_id and s.service_id = sv.id and s.state = 'scheduled'
                  and s.origin <> 'appointment' and s.starts_at > now()), '[]'::jsonb)) order by lower(sv.name), sv.id)
        from public.services sv
       where sv.workspace_id = p_workspace_id and sv.active and sv.offered_as in ('class', 'course')), '[]'::jsonb) end);
end;
$function$;

-- who may call them stays as it is
revoke execute on function public.my_sessions_page_v1(timestamptz, timestamptz, uuid, text, timestamptz, uuid) from public, anon;
revoke execute on function public.session_book_for_client_options_v2(uuid) from public, anon;

select public.set_deskilo_schema_version(1337);
