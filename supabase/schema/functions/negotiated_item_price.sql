-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.negotiated_item_price(p_member_id uuid, p_kind text, p_item_id uuid)
 RETURNS integer
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select (n.items -> p_kind ->> p_item_id::text)::int
    from public.price_negotiations n
    join public.members m on m.id = n.member_id
   where n.member_id = p_member_id and n.status = 'active' and n.valid_from <= public.workspace_today(m.workspace_id)
     and public.is_member_of(m.workspace_id)
     -- #5248: a deal applies only while Price negotiations is on; off, it stays stored
     and public.feature_effective(m.workspace_id, 'priceNegotiations')
   limit 1;
$function$
