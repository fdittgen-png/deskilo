CREATE OR REPLACE FUNCTION public.payment_term_due_on(p_day date, p_days integer, p_end_of_month boolean)
 RETURNS date
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
  select case when p_end_of_month
              then (date_trunc('month', p_day + p_days) + make_interval(months => 1))::date - 1
              else p_day + p_days end;
$function$
