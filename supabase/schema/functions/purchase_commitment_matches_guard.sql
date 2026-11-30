CREATE OR REPLACE FUNCTION public.purchase_commitment_matches_guard()
 RETURNS trigger
 LANGUAGE plpgsql
AS $function$
begin
  raise exception 'a commitment match is never edited or removed; reverse it';
end;
$function$
