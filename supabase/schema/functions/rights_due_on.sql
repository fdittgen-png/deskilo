CREATE OR REPLACE FUNCTION public.rights_due_on(p_received timestamp with time zone, p_timezone text, p_months integer)
 RETURNS date
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  -- `date + interval 'n months'` keeps the day of month and clamps to
  -- the last day when the target month is shorter.
  select ((p_received at time zone p_timezone)::date
          + make_interval(months => p_months))::date;
$function$
