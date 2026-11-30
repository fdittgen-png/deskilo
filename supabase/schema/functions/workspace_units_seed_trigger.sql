CREATE OR REPLACE FUNCTION public.workspace_units_seed_trigger()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.workspace_units_seed(new.id);
  return new;
end;
$function$
