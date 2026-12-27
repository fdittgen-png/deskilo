-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.interworkspace_door(p_purchase_order_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select exists (select 1 from public.interworkspace_changes c join public.interworkspace_orders o on o.id = c.order_id
    where c.id::text = current_setting('deskilo.interworkspace_change', true) and o.purchase_order_id = p_purchase_order_id
      and c.state = 'pending' and c.applying_xact = pg_current_xact_id());
$function$
