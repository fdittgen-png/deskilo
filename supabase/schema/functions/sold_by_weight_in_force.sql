-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.sold_by_weight_in_force(s services)
 RETURNS boolean
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
  select coalesce(s.sold_by_weight, n.sold_by_weight, q.sold_by_weight)
    from (select 1) one
    left join public.item_groups n on n.id = s.group_id
    left join public.item_groups q on q.id = n.parent_id
$function$
