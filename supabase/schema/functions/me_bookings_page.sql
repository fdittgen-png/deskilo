-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.me_bookings_page(p_me uuid, p_from timestamp with time zone, p_to timestamp with time zone, p_workspace_id uuid, p_direction text, p_after_start timestamp with time zone, p_after_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_page_size constant int := (public.setting_value(null::uuid, 'personal.reservation_page_size') #>> '{}')::int;
  v_max_days constant int := (public.setting_value(null::uuid, 'personal.reservation_max_window_days') #>> '{}')::int;
  v_to constant timestamptz := coalesce(p_to, p_from + make_interval(days => (public.setting_value(null::uuid, 'personal.reservation_window_days') #>> '{}')::int));
  v_asc constant boolean := p_direction = 'asc';
  v_rows jsonb;
  v_more boolean;
begin
  if p_from is null or p_direction is null or p_direction not in ('asc', 'desc') or (p_after_start is null) <> (p_after_id is null) then
    raise exception 'a window has a start, a direction asc or desc, and a cursor names both its start and its id'
      using errcode = 'DKN02', detail = 'bookings_page';
  end if;
  if v_to <= p_from or v_to - p_from > make_interval(days => v_max_days) then
    raise exception 'the window ends after it starts and spans at most % days', v_max_days
      using errcode = 'DKN02', detail = 'bookings_window';
  end if;
  select coalesce(jsonb_agg(to_jsonb(p) order by case when v_asc then p.starts_at end, case when v_asc then p.id end,
                                                 case when not v_asc then p.starts_at end desc, case when not v_asc then p.id end desc), '[]'::jsonb)
    into v_rows
    from (select r.id, r.workspace_id, w.name as workspace_name, w.timezone, own.status in ('active', 'paused') as member,
                 case when r.seat_id is not null then 'seat' when r.desk_id is not null then 'desk' when r.office_id is not null then 'office' else 'level' end as place_kind,
                 coalesce(r.seat_id, r.desk_id, r.office_id, r.level_id) as place_id,
                 coalesce(nullif(s.name, ''), nullif(d.name, ''), o.name, l.name, r.space_label, '') as place_label,
                 r.starts_at, r.ends_at, r.status, r.checked_in_at, r.checked_out_at, r.rented, c.opens_at as check_in_opens_at,
                 coalesce(public.business_now(r.workspace_id) >= c.opens_at and public.business_now(r.workspace_id) < r.ends_at, false) as can_check_in,
                 -- somebody at the business still decides about it: approving it, or a change of it
                 exists (select 1 from public.events e where e.workspace_id = r.workspace_id and e.status = 'pending' and e.reservation_id = r.id) as decision_pending
            from public.me_own_members(p_me) own
            join public.reservations r on r.member_id = own.id and r.workspace_id = own.workspace_id
            join public.workspaces w on w.id = r.workspace_id
            left join public.seats s on s.id = r.seat_id
            left join public.desks d on d.id = r.desk_id
            left join public.offices o on o.id = r.office_id
            left join public.levels l on l.id = r.level_id
           -- while the membership stands, also paused. A business's settings are read for nobody else, so check_in_reservation refuses them
           cross join lateral (select case when own.status in ('active', 'paused') and r.status = 'reserved' then public.reservation_check_in_opens_at(r.workspace_id, r.starts_at) end as opens_at) c
           where (p_workspace_id is null or r.workspace_id = p_workspace_id) and r.starts_at < v_to and r.ends_at > p_from
             and (p_after_start is null or case when v_asc then (r.starts_at, r.id) > (p_after_start, p_after_id) else (r.starts_at, r.id) < (p_after_start, p_after_id) end)
           order by case when v_asc then r.starts_at end, case when v_asc then r.id end, case when not v_asc then r.starts_at end desc, case when not v_asc then r.id end desc
           limit v_page_size + 1) p;
  -- one row past the page says there is more; it is not returned
  v_more := jsonb_array_length(v_rows) > v_page_size;
  if v_more then v_rows := v_rows - v_page_size; end if;
  return jsonb_build_object('schema_version', 1, 'items', v_rows, 'has_more', v_more, 'next', case when v_more then
    jsonb_build_object('after_start', v_rows -> (v_page_size - 1) -> 'starts_at', 'after_id', v_rows -> (v_page_size - 1) -> 'id') end);
end;
$function$
