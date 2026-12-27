-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.configuration_rows_items(p_workspace_id uuid, p_table text, p_rows jsonb, p_mode text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_out jsonb := '[]'::jsonb; v_row jsonb; v_d jsonb; v_name text; v_seen uuid[] := '{}'; v_r record;
  v_taken uuid[] := public.configuration_rows_taken(p_workspace_id, p_table, p_rows);
begin
  select e.value->>'name' into v_name from jsonb_array_elements(public.configuration_row_spec()) e where e.value->>'table' = p_table;
  for v_row in select value from jsonb_array_elements(p_rows) loop
    v_d := public.configuration_row_decide(p_workspace_id, p_table, v_row, p_mode, v_taken);
    if v_d->>'id' is not null then v_seen := v_seen || (v_d->>'id')::uuid; v_taken := v_taken || (v_d->>'id')::uuid; end if;
    if v_d->>'op' <> 'same' or jsonb_array_length(v_d->'kept') > 0 then
      v_out := v_out || (jsonb_build_object('scope', 'row', 'op', case when v_d->>'op' = 'add' then 'add' else 'change' end,
        'key', coalesce(nullif(v_row->>v_name, ''), v_row->>'code'), 'before', v_d->'local', 'after', coalesce(v_d->'local', '{}'::jsonb) || (v_d->'set'),
        'attention', v_d->>'op' = 'clash' or jsonb_array_length(v_d->'kept') > 0)
        || case when v_d->>'op' = 'clash' then '{"reason": "clash"}'::jsonb
                when jsonb_array_length(v_d->'kept') > 0 then jsonb_build_object('reason', 'changed_here', 'fields', v_d->'kept') else '{}'::jsonb end);
    end if;
  end loop;
  if p_mode = 'mirror' and p_table in ('services', 'session_entitlement_products')
     and not exists (select 1 from jsonb_array_elements(p_rows) e where public.configuration_row_here(p_workspace_id, p_table, e.value)->'missing' ? 'price') then
    for v_r in execute format('select t.name, public.configuration_row_out($1, %L, to_jsonb(t)) as data from public.%I t where t.workspace_id = $1 and t.active and t.id <> all ($2)%s order by t.name',
        p_table, p_table, case p_table when 'services' then '' else ' and t.legacy is null' end) using p_workspace_id, v_seen loop
      v_out := v_out || jsonb_build_object('scope', 'row', 'op', 'remove', 'key', v_r.name, 'before', v_r.data, 'after', null, 'attention', false);
    end loop;
  end if;
  return v_out;
end;
$function$
