CREATE OR REPLACE FUNCTION public.account_auth_locale(p_user uuid)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select l from (
    select coalesce(nullif(d.preferences ->> 'ui_locale', ''), nullif(p.preferred_locale, '')) as l
      from public.profiles p
      left join public.directory_people d on d.id = p.person_id
     where p.id = p_user) x
   where l in ('en', 'fr', 'de', 'es', 'it');
$function$
