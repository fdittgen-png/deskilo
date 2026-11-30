CREATE OR REPLACE FUNCTION public.bi_cost_allocation_rules_guard()
 RETURNS trigger
 LANGUAGE plpgsql
AS $function$
begin
  raise exception 'an allocation rule revision is never edited; append a revision';
end;
$function$
