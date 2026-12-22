-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.price_rule_quote(p_workspace_id uuid, p_kind text, p_id uuid, p_from timestamp with time zone, p_to timestamp with time zone, p_unit text DEFAULT NULL::text, p_practitioner_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
declare
  v_kind text := p_kind;
  v_id uuid := p_id;
  v_tz text;
  v_rules jsonb;
  v_quote jsonb;
  v_owner uuid[];
  -- the practitioner whose own lines are asked first; only a studio room has such lines
  v_whose uuid := case when p_kind = 'session_room' then p_practitioner_id end;
begin
  if p_from is null or p_to is null or p_to <= p_from or p_id is null then return null; end if;
  select w.timezone, coalesce(w.booking_rules, '{}'::jsonb) into v_tz, v_rules
    from public.workspaces w where w.id = p_workspace_id;
  for i in 1..6 loop
    v_owner := array[case when v_kind = 'product' then v_id end, case when v_kind = 'level' then v_id end,
                     case when v_kind = 'office' then v_id end, case when v_kind = 'desk' then v_id end,
                     case when v_kind = 'seat' then v_id end, case when v_kind = 'session_room' then v_id end, v_whose];
    exit when exists (select 1 from public.price_rule_lines l
                       where l.workspace_id = p_workspace_id and l.active
                         and array[l.product_id, l.level_id, l.office_id, l.desk_id, l.seat_id, l.session_room_id,
                                   l.practitioner_id] is not distinct from v_owner);
    -- a room without a line for this practitioner has its own, and one without any has those of the place it is
    if v_whose is not null then
      v_whose := null;
      continue;
    end if;
    if v_kind = 'session_room' then
      select r.place_kind, r.place_id into v_kind, v_id from public.session_rooms r
       where r.workspace_id = p_workspace_id and r.id = v_id;
      exit when v_id is null;
      continue;
    end if;
    exit when v_kind not in ('seat', 'desk', 'office')
           or not exists (select 1 from public.price_rule_fallbacks f
                           where f.workspace_id = p_workspace_id and coalesce(f.seat_id, f.desk_id, f.office_id) = v_id);
    select k, p into v_kind, v_id from (
      select 'desk' k, s.desk_id p from public.seats s where v_kind = 'seat' and s.id = v_id
      union all select 'office', d.office_id from public.desks d where v_kind = 'desk' and d.id = v_id
      union all select 'level', o.level_id from public.offices o where v_kind = 'office' and o.id = v_id) up;
    exit when v_id is null;
  end loop;
  select jsonb_build_object('line_id', l.id, 'owner_kind', case when v_whose is null then v_kind else 'practitioner' end,
                            'owner_id', coalesce(v_whose, v_id), 'unit', l.unit, 'mode', l.mode,
                            'units', c.n, 'unit_price_minor', l.price_minor, 'amount_minor', a.amount,
                            'currency', l.currency)
    into v_quote
    from public.price_rule_lines l
    cross join lateral (select public.price_units_in(l.unit, p_from, p_to, v_tz, v_rules) as n) c
    cross join lateral (select case l.mode when 'flat' then l.price_minor else c.n * l.price_minor end as amount) a
   where l.workspace_id = p_workspace_id and l.active
     and array[l.product_id, l.level_id, l.office_id, l.desk_id, l.seat_id, l.session_room_id,
               l.practitioner_id] is not distinct from v_owner
     and (p_unit is null or l.unit = p_unit)
     and c.n >= l.from_units and (l.to_units is null or c.n <= l.to_units)
   order by a.amount,
            array_position(array['hour', 'half_day', 'day', 'week', 'month', 'year', 'session', 'flat'], l.unit), l.id
   limit 1;
  return v_quote;
end;
$function$
