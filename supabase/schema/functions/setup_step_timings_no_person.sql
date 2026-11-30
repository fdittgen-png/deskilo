CREATE OR REPLACE FUNCTION public.setup_step_timings_no_person()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  new.created_by_user := null;
  new.modified_by_user := null;
  return new;
end;
$function$
