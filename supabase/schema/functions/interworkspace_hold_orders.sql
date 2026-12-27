-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.interworkspace_hold_orders(p_ids uuid[])
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_pair record;
begin
  for v_pair in select distinct least(o.workspace_id, o.buyer_workspace_id) as a, greatest(o.workspace_id, o.buyer_workspace_id) as b
      from public.interworkspace_orders o where o.id = any (p_ids) order by 1, 2 loop
    perform public.business_link_pair_lock(v_pair.a, v_pair.b);
  end loop;
end;
$function$
