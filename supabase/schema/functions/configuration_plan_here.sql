-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.configuration_plan_here(p_workspace_id uuid, p_plan jsonb, p_tables jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_plan jsonb := p_plan; v_lost jsonb := '[]'::jsonb; r record;
begin
  for r in select array[l.n - 1, o.n - 1, d.n - 1, s.n - 1]::text[] as at, l.v->>'name' as level, o.v->>'name' as office, d.v->>'name' as desk, s.v->>'name' as seat, s.v->'station' as station
             from jsonb_array_elements(case when jsonb_typeof(p_plan) = 'array' then p_plan else '[]'::jsonb end) with ordinality l(v, n),
                  jsonb_array_elements(coalesce(l.v->'offices', '[]'::jsonb)) with ordinality o(v, n),
                  jsonb_array_elements(coalesce(o.v->'desks', '[]'::jsonb)) with ordinality d(v, n),
                  jsonb_array_elements(coalesce(d.v->'seats', '[]'::jsonb)) with ordinality s(v, n)
            where coalesce(s.v#>>'{station,accessory}', '') <> ''
              and not exists (select 1 from public.accessories a where a.workspace_id = p_workspace_id and a.name = s.v#>>'{station,accessory}')
              and not exists (select 1 from jsonb_array_elements(coalesce(p_tables->'accessories', '[]'::jsonb)) a where a.value->>'name' = s.v#>>'{station,accessory}') loop
    if exists (select 1 from public.levels l join public.offices o on o.level_id = l.id join public.desks d on d.office_id = o.id
                 join public.seats s on s.desk_id = d.id join public.charging_stations c on c.seat_id = s.id
                where c.workspace_id = p_workspace_id and (l.name, o.name, d.name, s.name) = (r.level, r.office, r.desk, r.seat)) then
      v_plan := v_plan #- array[r.at[1], 'offices', r.at[2], 'desks', r.at[3], 'seats', r.at[4], 'station'];
    else
      v_plan := jsonb_set(v_plan, array[r.at[1], 'offices', r.at[2], 'desks', r.at[3], 'seats', r.at[4], 'station'], r.station || '{"accessory": null, "active": false}'::jsonb);
      v_lost := v_lost || jsonb_build_object('entity', 'floor_plan', 'code', 'unlinked', 'name', coalesce(nullif(r.seat, ''), r.station->>'name'), 'field', 'accessory',
        'reason', 'what it refers to did not arrive; choose it here');
    end if;
  end loop;
  return jsonb_build_object('plan', v_plan, 'lost', v_lost);
end;
$function$
