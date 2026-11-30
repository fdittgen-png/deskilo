CREATE OR REPLACE FUNCTION public.workspaces_cash_reasons_seed()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  perform public.counter_cash_reasons_seed(new.id, null);
  return new;
end;
$function$
