CREATE OR REPLACE FUNCTION public.number_sequence_effective_reset(p_date_part text, p_reset text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select case
    when public.number_sequence_pair_valid(p_date_part, p_reset) then p_reset
    when p_date_part = 'year' then 'yearly'
    else 'never'
  end;
$function$
