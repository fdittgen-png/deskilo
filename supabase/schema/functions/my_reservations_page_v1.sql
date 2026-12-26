-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.my_reservations_page_v1(p_from timestamp with time zone, p_to timestamp with time zone DEFAULT NULL::timestamp with time zone, p_workspace_id uuid DEFAULT NULL::uuid, p_direction text DEFAULT 'asc'::text, p_after_start timestamp with time zone DEFAULT NULL::timestamp with time zone, p_after_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
declare
  v_page_size int;
  v_max_days int;
  v_to timestamptz := p_to;
  v_rows jsonb;
  v_has_more boolean;
begin
  if auth.uid() is null or public.mcp_is_delegated() then
    raise exception 'personal read unavailable' using errcode = '42501';
  end if;
  if p_from is null then
    raise exception 'a start is required' using errcode = '22023';
  end if;
  if p_direction is null or p_direction not in ('asc', 'desc') then
    raise exception 'the direction is asc or desc' using errcode = '22023';
  end if;
  if (p_after_start is null) <> (p_after_id is null) then
    raise exception 'a cursor names both its start and its id' using errcode = '22023';
  end if;

  -- Resolved once, before the rows, with no workspace: this installation's
  -- platform values. A missing registry row raises here (unknown setting),
  -- never a hidden literal.
  v_page_size := (public.setting_value(null::uuid, 'personal.reservation_page_size') #>> '{}')::int;
  v_max_days := (public.setting_value(null::uuid, 'personal.reservation_max_window_days') #>> '{}')::int;
  if v_to is null then
    v_to := p_from + make_interval(days =>
      (public.setting_value(null::uuid, 'personal.reservation_window_days') #>> '{}')::int);
  end if;
  if v_to <= p_from then
    raise exception 'the window ends before it starts' using errcode = '22023';
  end if;
  if v_to - p_from > make_interval(days => v_max_days) then
    raise exception 'the window is longer than % days', v_max_days using errcode = '22023';
  end if;

  if p_direction = 'asc' then
    select coalesce(jsonb_agg(to_jsonb(p) order by p.starts_at asc, p.id asc), '[]'::jsonb)
      into v_rows
      from (
        select r.id, r.workspace_id, w.name as workspace_name,
               case when r.seat_id is not null then 'seat'
                    when r.desk_id is not null then 'desk'
                    when r.office_id is not null then 'office'
                    else 'level' end as place_kind,
               coalesce(r.seat_id, r.desk_id, r.office_id, r.level_id) as place_id,
               coalesce(nullif(s.name, ''), nullif(d.name, ''), o.name, l.name, r.space_label, '') as place_label,
               r.starts_at, r.ends_at, r.status, r.checked_in_at, r.checked_out_at, r.rented
          from public.reservations r
          join public.members m on m.id = r.member_id and m.workspace_id = r.workspace_id
          join public.workspaces w on w.id = r.workspace_id
          left join public.seats s on s.id = r.seat_id
          left join public.desks d on d.id = r.desk_id
          left join public.offices o on o.id = r.office_id
          left join public.levels l on l.id = r.level_id
         where m.user_id = auth.uid()
           and (p_workspace_id is null or r.workspace_id = p_workspace_id)
           and r.starts_at < v_to and r.ends_at > p_from
           and (p_after_start is null or (r.starts_at, r.id) > (p_after_start, p_after_id))
         order by r.starts_at asc, r.id asc
         limit v_page_size + 1) p;
  else
    select coalesce(jsonb_agg(to_jsonb(p) order by p.starts_at desc, p.id desc), '[]'::jsonb)
      into v_rows
      from (
        select r.id, r.workspace_id, w.name as workspace_name,
               case when r.seat_id is not null then 'seat'
                    when r.desk_id is not null then 'desk'
                    when r.office_id is not null then 'office'
                    else 'level' end as place_kind,
               coalesce(r.seat_id, r.desk_id, r.office_id, r.level_id) as place_id,
               coalesce(nullif(s.name, ''), nullif(d.name, ''), o.name, l.name, r.space_label, '') as place_label,
               r.starts_at, r.ends_at, r.status, r.checked_in_at, r.checked_out_at, r.rented
          from public.reservations r
          join public.members m on m.id = r.member_id and m.workspace_id = r.workspace_id
          join public.workspaces w on w.id = r.workspace_id
          left join public.seats s on s.id = r.seat_id
          left join public.desks d on d.id = r.desk_id
          left join public.offices o on o.id = r.office_id
          left join public.levels l on l.id = r.level_id
         where m.user_id = auth.uid()
           and (p_workspace_id is null or r.workspace_id = p_workspace_id)
           and r.starts_at < v_to and r.ends_at > p_from
           and (p_after_start is null or (r.starts_at, r.id) < (p_after_start, p_after_id))
         order by r.starts_at desc, r.id desc
         limit v_page_size + 1) p;
  end if;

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
