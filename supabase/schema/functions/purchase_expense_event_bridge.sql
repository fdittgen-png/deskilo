CREATE OR REPLACE FUNCTION public.purchase_expense_event_bridge()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.purchase_bridge_expense(new);
  return null;
end;
$function$
