CREATE OR REPLACE FUNCTION public.provenance_envelopes_immutable()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  if tg_op = 'DELETE' and not exists (select 1 from public.workspaces w where w.id = old.workspace_id) then
    return old;
  end if;
  raise exception 'provenance is written once and never changed' using errcode = '23514';
end;
$function$
