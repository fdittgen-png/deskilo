-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.interworkspace_compared(p_order interworkspace_orders, p_was_side text, p_was jsonb, p_now_side text, p_now jsonb)
 RETURNS TABLE(was jsonb, now jsonb, same boolean)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select q.was, q.now, coalesce(q.was is not null and q.now is not null and public.interworkspace_same_thing(p_order, q.sale, q.purchase)
      and case when p_was_side = p_now_side then (q.was ->> 'article_code', q.was ->> 'variant', q.was #>> '{unit,code}')
                 is not distinct from (q.now ->> 'article_code', q.now ->> 'variant', q.now #>> '{unit,code}')
               when coalesce(q.was ->> 'variant', '') = coalesce(q.now ->> 'variant', '') then true
               when coalesce(q.was ->> 'variant', '') = '' then position(q.now ->> 'variant' in q.was ->> 'description') > 0
               when coalesce(q.now ->> 'variant', '') = '' then position(q.was ->> 'variant' in q.now ->> 'description') > 0
               else false end, false)
    from (select x.sale, x.purchase, case when p_was_side = p_now_side or p_was_side = 'seller' then x.sale else x.purchase end as was,
                 case when p_was_side = p_now_side or p_was_side = 'seller' then x.purchase else x.sale end as now
            from public.interworkspace_paired(case when p_was_side = p_now_side then '{}' else p_order.line_matches end,
              case when p_was_side = p_now_side or p_was_side = 'seller' then p_was else p_now end,
              case when p_was_side = p_now_side or p_was_side = 'seller' then p_now else p_was end) x) q;
$function$
