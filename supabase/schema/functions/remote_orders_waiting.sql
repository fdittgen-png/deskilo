-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.remote_orders_waiting(p_link_id uuid)
 RETURNS SETOF timestamp with time zone
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select public.remote_order_waits_since(o) from public.remote_orders o
   where o.link_id = p_link_id and public.remote_order_waits_since(o) is not null
$function$
