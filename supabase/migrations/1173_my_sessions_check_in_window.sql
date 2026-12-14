-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (my_sessions_page_v1 restated with a narrower can_check_in; its shape and version unchanged)
--
-- #3635 (studio S6) -- the person's check-in is offered only where it is taken: my_sessions_page_v1's `can_check_in`
-- follows session_check_in_me_v1's window. It is never offered while the business sets sessions.self_check_in_minutes
-- to 0 (the door only), and never after the class has ended (the person checks in until its end; staff until the
-- attendance closes). Before, Me offered Check in in those two cases and the server refused it. Restated whole from 1147.

-- restates 1147: 4 of 93 lines change
create or replace function public.my_sessions_page_v1(
  p_from timestamptz,
  p_to timestamptz default null,
  p_workspace_id uuid default null,
  p_direction text default 'asc',
  p_after_start timestamptz default null,
  p_after_id uuid default null
)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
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
             s.service_id, coalesce(v.name, '') as service_name,
             coalesce(pr.display_name, '') as practitioner_name, coalesce(r.name, '') as room_name,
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
$fn$;
revoke execute on function public.my_sessions_page_v1(timestamptz, timestamptz, uuid, text, timestamptz, uuid)
  from public, anon;
grant execute on function public.my_sessions_page_v1(timestamptz, timestamptz, uuid, text, timestamptz, uuid)
  to authenticated;

select public.set_deskilo_schema_version(1173);
