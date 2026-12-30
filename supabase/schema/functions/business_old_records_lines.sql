-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_old_records_lines(p_rooms uuid[])
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_reads jsonb := '[]';
  v_table text;
  v_some jsonb;
begin
  foreach v_table in array public.records_of_access_at_rest() loop
    execute format('select coalesce(jsonb_agg(to_jsonb(t) - public.system_column_names() || jsonb_build_object(''record'', %L, ''at'', t.created_datetime) order by t.created_datetime), ''[]'')
                      from public.%I t join public.businesses_at_rest r on r.workspace_id = t.workspace_id where t.workspace_id = any ($1) and t.created_datetime >= r.rested_at',
                   v_table, v_table) into v_some using p_rooms;
    v_reads := v_reads || v_some;
  end loop;
  return jsonb_build_object('reads', v_reads, 'late_payments', (
    select coalesce(jsonb_agg(jsonb_build_object('provider', l.provider, 'number', l.number, 'kind', l.kind, 'day', l.arrived_on, 'by_itself', l.by_itself)
                              order by l.arrived_on, l.number), '[]') from public.business_late_payments l where l.workspace_id = any (p_rooms)));
end
$function$
