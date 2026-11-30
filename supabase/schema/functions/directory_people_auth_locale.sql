CREATE OR REPLACE FUNCTION public.directory_people_auth_locale()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if new.preferences ->> 'ui_locale' is distinct from old.preferences ->> 'ui_locale' then
    perform public.sync_auth_locale(p.id) from public.profiles p where p.person_id = new.id;
  end if;
  return new;
end;
$function$
