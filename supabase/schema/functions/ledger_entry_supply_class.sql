CREATE OR REPLACE FUNCTION public.ledger_entry_supply_class()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  new.supply_class := coalesce((
    select s.supply_class
      from public.events e
      join public.services s
        on s.id::text = e.payload ->> 'service_id'
       and s.workspace_id = e.workspace_id
     where e.id = new.event_id
       and new.kind = 'charge' and new.category = 'service'), 'property');
  return new;
end;
$function$
