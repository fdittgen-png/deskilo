-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.purchase_order_arrival_state(p_order_id uuid)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select case when bool_and(l.received_quantity + l.rejected_quantity - l.replaced_quantity >= l.quantity) then 'received'
              when bool_or(l.received_quantity + l.rejected_quantity > 0) then 'partly_received' else 'sent' end
    from public.purchase_order_lines l where l.order_id = p_order_id;
$function$
