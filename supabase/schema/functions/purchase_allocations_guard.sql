CREATE OR REPLACE FUNCTION public.purchase_allocations_guard()
 RETURNS trigger
 LANGUAGE plpgsql
AS $function$
begin
  raise exception 'a settlement allocation is never edited or removed; reverse it';
end;
$function$
