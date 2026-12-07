-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.customer_order_v1(p_workspace_id uuid, p_order_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_o public.customer_orders;
begin
  if not public.customer_orders_readable(p_workspace_id) then
    raise exception 'reading orders needs the right to issue or read finances' using errcode = 'DKN01';
  end if;
  select * into v_o from public.customer_orders o where o.id = p_order_id and o.workspace_id = p_workspace_id;
  if v_o.id is null then raise exception 'unknown order' using errcode = 'DKQ01'; end if;
  return public.customer_order_json(v_o);
end
$function$
