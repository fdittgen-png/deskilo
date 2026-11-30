CREATE OR REPLACE FUNCTION public.gen_invite_code()
 RETURNS text
 LANGUAGE sql
 SET search_path TO 'public'
AS $function$
  select string_agg(substr('ABCDEFGHJKLMNPQRSTUVWXYZ23456789', (floor(random()*32))::int + 1, 1), '')
  from generate_series(1, 10);
$function$
