CREATE OR REPLACE FUNCTION public.realtime_deletion_signal()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  insert into public.realtime_deletions (workspace_id, table_name)
  select distinct o.workspace_id, tg_table_name
    from old_rows o
   where o.workspace_id is not null
     and exists (select 1 from public.workspaces w where w.id = o.workspace_id);
  delete from public.realtime_deletions where signalled_at < now() - interval '10 minutes';
  return null;
end;
$function$
