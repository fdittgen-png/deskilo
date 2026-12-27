-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.interworkspace_make_sales_order_core(p_workspace_id uuid, p_actor uuid, p_customer uuid, p_terms jsonb, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_today date := public.workspace_today(p_workspace_id);
  v_wanted date := (p_terms ->> 'wanted_on')::date;
begin
  return public.save_customer_order_draft_core(p_workspace_id, p_actor, null, null, p_customer, v_today,
    case when v_wanted between v_today and v_today + 366 then v_wanted end, left(p_terms ->> 'reference', 120), '',
    (select jsonb_agg(public.interworkspace_sales_line(p_workspace_id, p_customer, l.e) order by l.i)
      from jsonb_array_elements(p_terms -> 'lines') with ordinality l(e, i)),
    null, null, p_request_id);
end;
$function$
