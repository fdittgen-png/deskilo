-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.negotiated_item_price(p_member_id uuid, p_kind text, p_item_id uuid)
 RETURNS integer
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select (n.items -> p_kind ->> p_item_id::text)::int
    from public.members m
    cross join lateral public.member_deal_in(m.id, public.workspace_today(m.workspace_id)) n
   where m.id = p_member_id
     and public.is_member_of(m.workspace_id)
     -- a deal applies only while Price negotiations is on; off, it stays stored
     and public.feature_effective(m.workspace_id, 'priceNegotiations')
$function$
