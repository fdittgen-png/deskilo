CREATE OR REPLACE FUNCTION public.number_sequence_date_rank(p_date_part text)
 RETURNS integer
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select case p_date_part when 'year' then 1 when 'year_month' then 2 else 0 end;
$function$
