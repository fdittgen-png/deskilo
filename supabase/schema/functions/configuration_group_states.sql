-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.configuration_group_states(p_set jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
declare
  v_groups text[];
  v_g text;
  v_items jsonb;
  v_arriving jsonb;
  v_state text;
  v_reason text;
  v_out jsonb := '[]'::jsonb;
begin
  select array_agg(g order by o) into v_groups
    from (select e.value->>'group' as g, min(e.ord) as o
            from jsonb_array_elements(coalesce(p_set->'entities', '[]'::jsonb)) with ordinality e(value, ord)
           group by 1) s;
  foreach v_g in array coalesce(v_groups, '{}') loop
    select coalesce(jsonb_agg(i.value || jsonb_build_object('entity', e.value->>'key', 'label', i.value->>'key')
                              order by e.ord, i.ord), '[]'::jsonb)
      into v_items
      from jsonb_array_elements(p_set->'entities') with ordinality e(value, ord)
      cross join lateral jsonb_array_elements(e.value->'items') with ordinality i(value, ord)
     where e.value->>'group' = v_g;
    v_reason := null;
    select coalesce(jsonb_agg(x.value), '[]'::jsonb) into v_arriving
      from jsonb_array_elements(v_items) x where coalesce(x.value->>'reason', '') not in ('currency', 'unlinked');
    if jsonb_array_length(v_arriving) = 0 then
      v_state := 'matching';
    elsif exists (select 1 from jsonb_array_elements(v_arriving) x where coalesce((x.value->>'attention')::boolean, false)) then
      v_state := 'needs_attention';
      select string_agg(distinct x.value->>'reason', ',') into v_reason
        from jsonb_array_elements(v_arriving) x where coalesce((x.value->>'attention')::boolean, false);
    elsif not exists (select 1 from jsonb_array_elements(v_arriving) x where x.value->>'op' <> 'add') then
      v_state := 'new';
    else
      v_state := 'change';
    end if;
    v_out := v_out || jsonb_build_object('group', v_g, 'state', v_state, 'items', v_items, 'reason', v_reason);
  end loop;
  return v_out;
end $function$
