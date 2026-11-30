CREATE OR REPLACE FUNCTION public.profiles_auth_locale()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  perform public.sync_auth_locale(new.id);
  return new;
end;
$function$
