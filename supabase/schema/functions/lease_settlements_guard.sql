CREATE OR REPLACE FUNCTION public.lease_settlements_guard()
 RETURNS trigger
 LANGUAGE plpgsql
AS $function$
begin
  raise exception 'a lease settlement is final: it is never edited or deleted';
end;
$function$
