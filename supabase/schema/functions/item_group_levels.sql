-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.item_group_levels(p_group_id uuid)
 RETURNS jsonb[]
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(array[to_jsonb(n)] || case when q.id is null then array[]::jsonb[] else array[to_jsonb(q)] end, array[]::jsonb[])
    from (select 1) one
    left join public.item_groups n on n.id = p_group_id
    left join public.item_groups q on q.id = n.parent_id
$function$
