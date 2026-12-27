-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.interworkspace_tell_source(p_workspace_id uuid, p_source_kind text, p_source_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_id uuid;
begin
  for v_id in select x from public.interworkspace_orders_of(p_workspace_id, p_source_kind, p_source_id) x order by x loop
    perform public.interworkspace_tell_shipment(v_id);
  end loop;
end;
$function$
