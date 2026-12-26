-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.interworkspace_stands(p_order interworkspace_orders)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select exists (select 1 from public.billing_party_links l where l.id = p_order.billing_link_id and l.state = 'confirmed')
     and exists (select 1 from public.party_links l where l.id = p_order.party_link_id and l.state = 'confirmed');
$function$
