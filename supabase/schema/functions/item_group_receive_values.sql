-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.item_group_receive_values(p_item_id uuid)
 RETURNS TABLE(receive_unit text, receive_num bigint, receive_den bigint)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(s.default_receive_unit, n.default_receive_unit, q.default_receive_unit),
         coalesce(s.default_receive_factor_num, n.default_receive_factor_num, q.default_receive_factor_num),
         coalesce(s.default_receive_factor_den, n.default_receive_factor_den, q.default_receive_factor_den)
    from public.services s
    left join public.item_groups n on n.id = s.group_id
    left join public.item_groups q on q.id = n.parent_id
   where s.id = p_item_id;
$function$
