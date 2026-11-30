CREATE OR REPLACE FUNCTION public.my_directory_person()
 RETURNS uuid
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_person uuid;
begin
  if auth.uid() is null then raise exception 'not authenticated'; end if;
  select person_id into v_person from public.profiles where id = auth.uid();
  return v_person;
end;
$function$
