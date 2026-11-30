CREATE OR REPLACE FUNCTION public.profile_full_name(p profiles)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select coalesce(nullif(btrim(coalesce(p.company, '')), ''),
                  public.profile_person_name(p));
$function$
