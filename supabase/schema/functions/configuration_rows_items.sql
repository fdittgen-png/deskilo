-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.configuration_rows_items(p_workspace_id uuid, p_table text, p_rows jsonb, p_mode text)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select public.configuration_rows_items(p_workspace_id, p_table, p_rows, p_mode, '{}'::jsonb);
$function$

CREATE OR REPLACE FUNCTION public.configuration_rows_items(p_workspace_id uuid, p_table text, p_rows jsonb, p_mode text, p_tables jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_out jsonb := '[]'::jsonb; v_row jsonb; v_d jsonb; v_name text; v_seen uuid[] := '{}'; v_r record;
  v_spec jsonb; v_title text; v_new text[] := '{}'; v_same text;
  v_taken uuid[] := public.configuration_rows_taken(p_workspace_id, p_table, p_rows);
begin
  select e.value->>'name', e.value into v_name, v_spec from jsonb_array_elements(public.configuration_row_spec()) e where e.value->>'table' = p_table;
  for v_row in select value from jsonb_array_elements(p_rows) loop
    v_d := public.configuration_row_decide(p_workspace_id, p_table, v_row, p_mode, v_taken);
    v_title := coalesce(nullif(v_row->>v_name, ''), v_row->>'code', public.configuration_row_title(p_workspace_id, v_spec, v_row, p_tables));
    -- the second of a name in one file: the import finds the first one written, so the preview says the same
    if v_d->>'op' = 'add' and v_spec ? 'gone' then
      v_same := lower(btrim(case when v_spec ? 'match' then (select jsonb_agg(v_row->f order by n) from jsonb_array_elements_text(v_spec->'match') with ordinality m(f, n))::text else v_title end));
      if v_same = any (v_new) then v_d := v_d || '{"op": "clash"}'::jsonb; else v_new := v_new || v_same; end if;
    end if;
    if v_d->>'id' is not null then v_seen := v_seen || (v_d->>'id')::uuid; v_taken := v_taken || (v_d->>'id')::uuid; end if;
    if v_d->>'op' <> 'same' or jsonb_array_length(v_d->'kept') > 0 then
      v_out := v_out || (jsonb_build_object('scope', 'row', 'op', case when v_d->>'op' in ('add', 'refuse') then 'add' else 'change' end,
        'key', v_title, 'before', v_d->'local', 'after', coalesce(v_d->'local', '{}'::jsonb) || (v_d->'set'),
        'attention', v_d->>'op' = 'clash' or v_d->>'op' = 'refuse' and not public.configuration_row_promised(v_spec, v_row, v_d->'missing', p_tables) or jsonb_array_length(v_d->'kept') > 0)
        || case when v_d->>'op' = 'clash' then '{"reason": "clash"}'::jsonb
                when v_d->>'op' = 'refuse' and not public.configuration_row_promised(v_spec, v_row, v_d->'missing', p_tables)
                  then jsonb_build_object('reason', case when v_d->'missing' ? 'price' then 'currency' else 'unlinked' end, 'fields', v_d->'missing')
                when jsonb_array_length(v_d->'kept') > 0 then jsonb_build_object('reason', 'changed_here', 'fields', v_d->'kept') else '{}'::jsonb end);
    end if;
  end loop;
  if p_mode = 'mirror' and p_table in ('services', 'session_entitlement_products', 'guest_pass_offers', 'charge_codes', 'price_rule_lines')
     and not exists (select 1 from jsonb_array_elements(p_rows) e where public.configuration_row_here(p_workspace_id, p_table, e.value)->'missing' ? 'price') then
    for v_r in execute format('select public.configuration_row_out($1, %1$L, to_jsonb(t)) as data from public.%1$I t where t.workspace_id = $1 and t.active and t.id <> all ($2)%2$s order by t.%3$I, t.id',
        p_table, case p_table when 'session_entitlement_products' then ' and t.legacy is null' when 'price_rule_lines' then ' and t.practitioner_id is null' else '' end,
        coalesce(v_name, 'id')) using p_workspace_id, v_seen loop
      v_out := v_out || jsonb_build_object('scope', 'row', 'op', 'remove', 'key', coalesce(v_r.data->>v_name, public.configuration_row_title(p_workspace_id, v_spec, v_r.data, '{}'::jsonb)), 'before', v_r.data, 'after', null, 'attention', false);
    end loop;
  end if;
  return v_out;
end;
$function$
