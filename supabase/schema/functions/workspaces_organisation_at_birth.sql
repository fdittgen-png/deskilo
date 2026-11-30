CREATE OR REPLACE FUNCTION public.workspaces_organisation_at_birth()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  new.organisation_id := case when new.pair_id is null then null else
    (select w.organisation_id from public.workspaces w
      where w.pair_id = new.pair_id and w.id <> new.id order by w.id limit 1) end;
  return new;
end;
$function$
