-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_place_v1(p_workspace_id uuid, p_member members, p_args jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_res uuid := public.mcp_uuid_arg(p_args, 'reservation_id', false);
  v_seat uuid := public.mcp_uuid_arg(p_args, 'seat_id', false);
  v_desk uuid := public.mcp_uuid_arg(p_args, 'desk_id', false);
  v_office uuid := public.mcp_uuid_arg(p_args, 'office_id', false);
  v_level uuid := public.mcp_uuid_arg(p_args, 'level_id', false);
  v_image boolean := coalesce(p_args->>'include_image', 'false') = 'true';
  v_given integer;
  v_reservation public.reservations;
  v_seat_row public.seats;
  v_desk_row public.desks;
  v_office_row public.offices;
  v_level_row public.levels;
  v_kind text;
  v_name text;
  v_seats integer;
  v_amenities jsonb;
  v_whole boolean;
  v_render jsonb;
begin
  v_given := (v_res is not null)::int + (v_seat is not null)::int + (v_desk is not null)::int
           + (v_office is not null)::int + (v_level is not null)::int;
  if v_given <> 1 then
    return jsonb_build_object('refused', 'validation_error', 'code', 'invalid_arguments');
  end if;
  -- A place by its id shows the workspace's structure: that is the
  -- workspace ceiling's, as for get_availability. One's own booking is not.
  if v_res is null and coalesce(p_args->>'_ceiling', 'own') <> 'workspace'
     and not exists (select 1 from public.resource_favorites f
                      where f.member_id = p_member.id
                        and f.resource_id = coalesce(v_seat, v_desk, v_office, v_level)) then
    return jsonb_build_object('refused', 'denied', 'code', 'target_ceiling');
  end if;
  if v_res is not null then
    select * into v_reservation from public.reservations
     where id = v_res and workspace_id = p_workspace_id and member_id = p_member.id;
    if v_reservation.id is null then
      return jsonb_build_object('refused', 'not_found', 'code', 'not_found');
    end if;
    v_seat := v_reservation.seat_id; v_desk := v_reservation.desk_id;
    v_office := v_reservation.office_id; v_level := v_reservation.level_id;
  end if;

  if v_seat is not null then
    select * into v_seat_row from public.seats where id = v_seat and workspace_id = p_workspace_id;
    if v_seat_row.id is null then return jsonb_build_object('refused', 'not_found', 'code', 'not_found'); end if;
    v_desk := v_seat_row.desk_id;
  end if;
  if v_desk is not null then
    select * into v_desk_row from public.desks where id = v_desk and workspace_id = p_workspace_id;
    if v_desk_row.id is null then return jsonb_build_object('refused', 'not_found', 'code', 'not_found'); end if;
    v_office := v_desk_row.office_id;
  end if;
  if v_office is not null then
    select * into v_office_row from public.offices where id = v_office and workspace_id = p_workspace_id;
    if v_office_row.id is null then return jsonb_build_object('refused', 'not_found', 'code', 'not_found'); end if;
    v_level := v_office_row.level_id;
  end if;
  select * into v_level_row from public.levels where id = v_level and workspace_id = p_workspace_id;
  if v_level_row.id is null
     or not public.place_visible_to(p_member.id, v_office, case when v_office is null then v_level end) then
    return jsonb_build_object('refused', 'not_found', 'code', 'not_found');
  end if;

  v_kind := case when v_seat_row.id is not null then 'seat'
                 when v_desk_row.id is not null then 'desk'
                 when v_office_row.id is not null then 'office' else 'level' end;
  v_name := case v_kind when 'seat' then v_seat_row.name when 'desk' then v_desk_row.name
                        when 'office' then v_office_row.name else v_level_row.name end;
  v_whole := case v_kind when 'desk' then v_desk_row.bookable_as_whole
                         when 'office' then v_office_row.bookable_as_whole
                         when 'level' then v_level_row.bookable_as_whole end;
  select count(*)::int into v_seats
    from public.seats s
    join public.desks d on d.id = s.desk_id
    join public.offices o on o.id = d.office_id
   where s.workspace_id = p_workspace_id
     and case v_kind when 'seat' then s.id = v_seat_row.id
                     when 'desk' then d.id = v_desk_row.id
                     when 'office' then o.id = v_office_row.id
                     else o.level_id = v_level_row.id end;
  select coalesce(jsonb_agg(a order by a), '[]'::jsonb) into v_amenities
    from (select distinct unnest(s.amenities) a
            from public.seats s
            join public.desks d on d.id = s.desk_id
            join public.offices o on o.id = d.office_id
           where s.workspace_id = p_workspace_id
             and case v_kind when 'seat' then s.id = v_seat_row.id
                             when 'desk' then d.id = v_desk_row.id
                             when 'office' then o.id = v_office_row.id
                             else o.level_id = v_level_row.id end
           limit 20) q;

  if v_image then
    -- The level's plan as the app draws it, bounded: a level too large to
    -- draw legibly is not drawn, and the answer says the image is
    -- unavailable rather than sending a partial one.
    select jsonb_build_object(
      'highlight', jsonb_build_object('kind', v_kind, 'id',
        case v_kind when 'seat' then v_seat_row.id when 'desk' then v_desk_row.id
                    when 'office' then v_office_row.id else v_level_row.id end),
      'offices', coalesce((select jsonb_agg(jsonb_build_array(o.id, o.x, o.y, o.w, o.h, o.color) order by o.id)
                             from public.offices o where o.level_id = v_level_row.id), '[]'::jsonb),
      'desks', coalesce((select jsonb_agg(jsonb_build_array(d.id, d.office_id, d.x, d.y, d.w, d.h) order by d.id)
                           from public.desks d join public.offices o on o.id = d.office_id
                          where o.level_id = v_level_row.id), '[]'::jsonb),
      'seats', coalesce((select jsonb_agg(jsonb_build_array(s.id, s.desk_id, s.x, s.y, s.orientation::text) order by s.id)
                           from public.seats s join public.desks d on d.id = s.desk_id
                           join public.offices o on o.id = d.office_id
                          where o.level_id = v_level_row.id), '[]'::jsonb))
      into v_render;
    if jsonb_array_length(v_render->'offices') > 200
       or jsonb_array_length(v_render->'desks') > 800
       or jsonb_array_length(v_render->'seats') > 2000
       or jsonb_array_length(v_render->'offices') = 0 then
      v_render := null;
    end if;
  end if;

  return jsonb_strip_nulls(jsonb_build_object(
    'kind', v_kind,
    'level_id', v_level_row.id, 'office_id', v_office_row.id,
    'desk_id', v_desk_row.id, 'seat_id', v_seat_row.id,
    'reservation_id', v_reservation.id,
    'label', public.mcp_place_label(v_seat_row.id, v_desk_row.id, v_office_row.id, v_level_row.id),
    'name', v_name,
    'seats', v_seats,
    'amenities', v_amenities,
    'bookable_as_whole', v_whole,
    'favorite', case when public.feature_effective(p_workspace_id, 'placeFeedback')
                     then (public.place_rating_summary(p_workspace_id, v_kind,
                       case v_kind when 'seat' then v_seat_row.id when 'desk' then v_desk_row.id
                                   when 'office' then v_office_row.id else v_level_row.id end,
                       p_member.id))->'favorite' end,
    'rating', case when public.feature_effective(p_workspace_id, 'placeFeedback')
                   then (public.place_rating_summary(p_workspace_id, v_kind,
                     case v_kind when 'seat' then v_seat_row.id when 'desk' then v_desk_row.id
                                 when 'office' then v_office_row.id else v_level_row.id end,
                     p_member.id)) - 'favorite' end,
    'image_requested', v_image,
    'image_available', case when v_image then v_render is not null else true end,
    'render', case when v_render is null then null else (v_render::text) end));
end;
$function$
