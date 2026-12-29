-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_connections_v1(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_main uuid := public.business_move_owner_require(p_workspace_id);
  v_rest text := (select r.reason from public.businesses_at_rest r where r.workspace_id = v_main);
  v_here jsonb := public.business_connections_here(array[v_main]);
  v_move public.business_moves;
  -- a business that came and now leaves again reads what it leaves behind
  v_arrived boolean := not exists (select 1 from public.business_departures d where d.business_id = v_main and d.ended_at is null);
begin
  select * into v_move from public.business_moves m where m.workspace_id = v_main order by m.moved_at desc limit 1;
  v_arrived := v_arrived and v_move.id is not null;
  return jsonb_build_object('arrived', v_arrived, 'at_rest', v_rest is not null, 'known', not v_arrived or v_move.connections is not null,
    'connections', (
      select coalesce(jsonb_agg(jsonb_build_object('kind', k.kind, 'group', k.group_key, 'name', h.e ->> 'name', 'had', (h.e ->> 'count')::integer,
               'now', case when v_arrived then coalesce((select (n ->> 'count')::integer from jsonb_array_elements(v_here) n
                                                          where n ->> 'kind' = k.kind and n ->> 'name' = h.e ->> 'name'), 0) end) order by k.place, h.e ->> 'name'), '[]')
        from jsonb_array_elements(case when v_arrived then coalesce(v_move.connections, '[]') else v_here end) h(e)
        join public.business_connection_kinds() k on k.kind = h.e ->> 'kind'),
    'first_run', case when v_rest = 'arrived' then public.business_first_run(v_main) end,
    -- handed back, this server asks the provider itself: what stays is what a person compares
    'late', (select coalesce(jsonb_agg(jsonb_build_object('provider', l.provider, 'number', l.number, 'kind', l.kind, 'day', l.arrived_on,
                                                          'by_itself', l.by_itself) order by l.arrived_on desc, l.number), '[]')
               from public.business_late_payments l
              where l.workspace_id = any (public.business_rest_rooms(v_main)) and (v_rest is not distinct from 'moved_away' or not l.by_itself)));
end
$function$
