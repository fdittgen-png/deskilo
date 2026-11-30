CREATE OR REPLACE FUNCTION public.database_administrator_deleted()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if old.status = 'active' and not exists (
       select 1 from public.database_administrators
        where installation_id = old.installation_id and status = 'active') then
    update public.mcp_runtime set enabled = false where enabled;
    insert into public.database_authority_audit (installation_id, action, actor, target_user_id)
    values (old.installation_id, 'last_administrator_deleted', 'system', old.local_user_id);
  end if;
  return old;
end;
$function$
