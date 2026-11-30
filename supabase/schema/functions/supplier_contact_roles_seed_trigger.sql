CREATE OR REPLACE FUNCTION public.supplier_contact_roles_seed_trigger()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.supplier_contact_roles_seed(new.id);
  return new;
end;
$function$
