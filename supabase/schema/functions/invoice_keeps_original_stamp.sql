CREATE OR REPLACE FUNCTION public.invoice_keeps_original_stamp()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  new.keeps_original := true;
  return new;
end;
$function$
