-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.configuration_rows_changed_here(p_workspace_id uuid, p_tables jsonb)
 RETURNS text[]
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_o record; v_out text[] := '{}'; v_id uuid; v_row jsonb; v_local jsonb; v_missing jsonb; v_gone text;
begin
  for v_o in
    select s.value as spec, e.value as data, o.applied
      from jsonb_array_elements(public.configuration_row_spec()) s
      cross join lateral jsonb_array_elements(case when jsonb_typeof(p_tables -> (s.value->>'table')) = 'array'
                                                   then p_tables -> (s.value->>'table') else '[]'::jsonb end) e
      join public.configuration_row_origins o on o.workspace_id = p_workspace_id and o.row_table = s.value->>'table'
                                             and o.row_key = e.value->>'row_key' and o.brought
  loop
    v_id := public.configuration_row_find(p_workspace_id, v_o.spec->>'table', v_o.data->>'row_key');
    if v_id is not null then
      execute format('select to_jsonb(t) from public.%I t where t.id = $1', v_o.spec->>'table') into v_row using v_id;
      v_gone := v_row ->> (v_o.spec->>'gone');
      v_local := public.configuration_row_local(p_workspace_id, v_o.spec->>'table', v_id);
      v_missing := public.configuration_row_here(p_workspace_id, v_o.spec->>'table', v_o.data) -> 'missing';
      -- what could not arrive (a price in another currency) and the offer it keeps closed are open work, not a change
      continue when coalesce(v_gone, 'false') = 'false' and not public.configuration_value_changed(
        case when jsonb_array_length(coalesce(v_missing, '[]'::jsonb)) = 0 then v_o.applied
             else v_o.applied - array(select jsonb_array_elements_text(v_missing)) - 'active' - coalesce(v_o.spec->>'price', '') end, v_local);
    end if;
    v_out := v_out || ((v_o.spec->>'entity') || '|' || coalesce(nullif(v_o.data->>(v_o.spec->>'name'), ''), v_o.data->>'code',
      public.configuration_row_title(p_workspace_id, v_o.spec, v_o.data, p_tables), ''));
  end loop;
  return v_out;
end;
$function$
