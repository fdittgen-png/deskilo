-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.interworkspace_auto(p_order interworkspace_orders, p_side text)
 RETURNS uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select m.id
    from (select l.workspace_id, l.auto_accept_by, 'issueInvoices' as needs from public.billing_party_links l
           where p_side = 'seller' and l.id = p_order.billing_link_id and l.state = 'confirmed' and l.auto_accept
          union all
          select l.workspace_id, l.auto_accept_by, 'managePurchases' from public.party_links l
           where p_side = 'buyer' and l.id = p_order.party_link_id and l.state = 'confirmed' and l.auto_accept) s
    join public.members m on m.id = s.auto_accept_by and m.workspace_id = s.workspace_id and m.status = 'active'
   where public.member_has_permission(m.id, s.needs);
$function$
