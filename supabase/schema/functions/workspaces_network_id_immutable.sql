CREATE OR REPLACE FUNCTION public.workspaces_network_id_immutable()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  if new.network_id is distinct from old.network_id then
    raise exception 'a workspace''s network id is its birth record and never changes';
  end if;
  return new;
end;
$function$
