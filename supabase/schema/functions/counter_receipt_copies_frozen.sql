CREATE OR REPLACE FUNCTION public.counter_receipt_copies_frozen()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  raise exception 'a copy of a receipt is never edited or deleted' using errcode = 'DKL03';
end;
$function$
