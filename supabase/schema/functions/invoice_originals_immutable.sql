CREATE OR REPLACE FUNCTION public.invoice_originals_immutable()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  raise exception 'an invoice''s original is never changed' using errcode = '42501';
end;
$function$
