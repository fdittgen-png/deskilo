-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.configuration_rows_export(p_workspace_id uuid, p_table text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_out jsonb; v_where text; v_name text;
begin
  select e.value->>'name' into v_name from jsonb_array_elements(public.configuration_row_spec()) e where e.value->>'table' = p_table;
  if (select e.value ? 'list' from jsonb_array_elements(public.configuration_row_spec()) e where e.value->>'table' = p_table) then
    return public.configuration_list_export(p_workspace_id, (select e.value from jsonb_array_elements(public.configuration_row_spec()) e where e.value->>'table' = p_table));
  end if;
  v_where := case p_table
    when 'workspace_units' then 'not t.built_in and not t.archived'
    when 'session_rooms' then 't.retired_at is null'
    when 'service_categories' then $w$t.retired_at is null and (not t.built_in or t.label <> '' or t.words <> '{}'::jsonb
      or num_nonnulls(t.session_opens_days, t.session_closes_minutes, t.session_cancel_hours, t.session_late_cost, t.session_no_show_cost,
           t.session_min_participants, t.session_max_places, t.session_waiting_list, t.session_promote_until_minutes) > 0
      or exists (select 1 from public.services s where s.category_id = t.id)
      or exists (select 1 from public.service_category_rooms r where r.category_id = t.id)
      or exists (select 1 from public.session_entitlement_products p where p.workspace_id = t.workspace_id and t.id = any (p.category_ids)))$w$
    when 'session_entitlement_products' then 't.legacy is null'
    else 'true' end;
  execute format('select jsonb_agg(public.configuration_row_out($1, %L, to_jsonb(t)) order by t.%I, t.id) from public.%I t where t.workspace_id = $1 and (%s)',
    p_table, v_name, p_table, v_where) into v_out using p_workspace_id;
  return coalesce(v_out, '[]'::jsonb);
end;
$function$
