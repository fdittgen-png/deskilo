CREATE OR REPLACE FUNCTION public.event_decisions_fill_workspace()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  select e.workspace_id into new.workspace_id from public.events e where e.id = new.event_id;
  return new;
end;
$function$
