CREATE OR REPLACE FUNCTION public.stock_real_site(p_location_id uuid)
 RETURNS uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select case when k.virtual or l.kind = 'in_transit' then null else public.stock_site_of(l.id) end
    from public.stock_locations l join public.stock_location_kinds k on k.key = l.kind
   where l.id = p_location_id
$function$
