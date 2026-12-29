-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.interworkspace_same_thing(p_order interworkspace_orders, p_sale jsonb, p_purchase jsonb)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select public.interworkspace_same_text(p_sale, p_purchase) and case
    when p_sale ->> 'article_code' is not null and p_purchase ->> 'article_code' is not null then
      p_sale ->> 'article_code' = p_purchase ->> 'article_code'
      or exists (select 1 from public.billing_party_links b
          cross join lateral public.interworkspace_seller_item(p_order.workspace_id, b.member_id, p_purchase ->> 'article_code') f
          where b.id = p_order.billing_link_id
            and public.interworkspace_seller_code(p_order.workspace_id, f.item_id, f.variant_id) = p_sale ->> 'article_code')
    when coalesce(p_purchase ->> 'variant', '') = '' then true
    when coalesce(p_sale ->> 'variant', '') <> '' then p_sale ->> 'variant' = p_purchase ->> 'variant'
    else position(p_purchase ->> 'variant' in coalesce(p_sale ->> 'description', '')) > 0 end;
$function$
