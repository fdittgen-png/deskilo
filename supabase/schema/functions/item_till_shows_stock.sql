CREATE OR REPLACE FUNCTION public.item_till_shows_stock(s services)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select coalesce(s.till_shows_stock, n.till_shows_stock, q.till_shows_stock, false)
    from (select 1) one
    left join public.item_groups n on n.id = s.group_id
    left join public.item_groups q on q.id = n.parent_id
$function$
