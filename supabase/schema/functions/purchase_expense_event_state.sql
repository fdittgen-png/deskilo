CREATE OR REPLACE FUNCTION public.purchase_expense_event_state()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.purchase_apply_event_state(new);
  return null;
end;
$function$
