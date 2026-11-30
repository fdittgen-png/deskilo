CREATE OR REPLACE FUNCTION public.stock_locations_address_follow()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  update public.stock_locations c set code = c.code where c.parent_id = new.id;
  return null;
end
$function$
