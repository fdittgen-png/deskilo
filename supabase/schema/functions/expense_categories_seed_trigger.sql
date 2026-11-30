CREATE OR REPLACE FUNCTION public.expense_categories_seed_trigger()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.expense_categories_seed(new.id);
  return new;
end;
$function$
