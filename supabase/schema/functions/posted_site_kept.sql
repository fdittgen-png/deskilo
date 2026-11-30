CREATE OR REPLACE FUNCTION public.posted_site_kept()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  raise exception 'the site of a posted row never changes' using errcode = 'DKL03';
end;
$function$
