-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.remote_order_comes_back(p_purchase_order_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select exists (select 1 from public.remote_orders o where o.purchase_order_id = p_purchase_order_id
                    and o.state in ('declined', 'withdrawn', 'check') and o.id::text = current_setting('deskilo.remote_order', true))
     and not exists (select 1 from public.remote_orders o where o.purchase_order_id = p_purchase_order_id
                        and o.state in ('sending', 'received', 'confirmed', 'withdrawing'))
$function$
