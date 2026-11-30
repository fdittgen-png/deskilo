CREATE OR REPLACE FUNCTION public.federation_outcome_refused(p_outcome text)
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select p_outcome is not null
     and p_outcome not in ('applied', 'renewed', 'staged', 'reconciled', 'duplicate', 'superseded', 'held');
$function$
