CREATE OR REPLACE FUNCTION public.revoke_database_admin_internal(p_target uuid, p_actor text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_count int;
begin
  perform pg_advisory_xact_lock(hashtextextended('database_administrators', 1608));
  if not exists (select 1 from public.database_administrators
                  where installation_id = public.installation_id() and local_user_id = p_target
                    and status = 'active') then
    return jsonb_build_object('status', 'unchanged');
  end if;
  select count(*) into v_count from public.database_administrators
   where installation_id = public.installation_id() and status = 'active';
  if v_count <= 1 then
    raise exception 'the last database administrator cannot be removed; add a successor first';
  end if;
  update public.database_administrators set status = 'revoked', revoked_at = now()
   where installation_id = public.installation_id() and local_user_id = p_target and status = 'active';
  insert into public.database_authority_audit (installation_id, action, actor, target_user_id)
  values (public.installation_id(), 'administrator_revoked', p_actor, p_target);
  return jsonb_build_object('status', 'revoked');
end;
$function$
