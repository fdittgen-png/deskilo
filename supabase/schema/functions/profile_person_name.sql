CREATE OR REPLACE FUNCTION public.profile_person_name(p profiles)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select case
    when btrim(coalesce(p.first_name, '')) = '' then upper(btrim(coalesce(p.last_name, '')))
    when btrim(coalesce(p.last_name, ''))  = '' then btrim(p.first_name)
    else btrim(p.first_name) || ' ' || upper(btrim(p.last_name))
  end;
$function$
