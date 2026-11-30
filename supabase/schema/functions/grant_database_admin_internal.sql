-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.grant_database_admin_internal(p_target uuid, p_can_provision boolean, p_granted_by text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_binding uuid;
  v_existing public.database_administrators;
begin
  perform pg_advisory_xact_lock(hashtextextended('database_administrators', 1608));
  select id into v_binding from public.identity_bindings
   where local_user_id = p_target and status = 'active'
     and installation_id = public.installation_id();
  if v_binding is null then
    raise exception 'the target has no verified identity binding on this installation';
  end if;
  select * into v_existing from public.database_administrators
   where installation_id = public.installation_id() and local_user_id = p_target and status = 'active';
  if v_existing.id is not null then
    if v_existing.can_provision = p_can_provision then
      return jsonb_build_object('status', 'unchanged', 'administrator', v_existing.id);
    end if;
    update public.database_administrators set status = 'revoked', revoked_at = now()
     where id = v_existing.id;
  end if;
  insert into public.database_administrators
    (installation_id, binding_id, local_user_id, can_provision, granted_by)
  values (public.installation_id(), v_binding, p_target, p_can_provision, p_granted_by)
  returning * into v_existing;
  insert into public.database_authority_audit (installation_id, action, actor, target_user_id, detail)
  values (public.installation_id(), 'administrator_granted', p_granted_by, p_target,
          jsonb_build_object('can_provision', p_can_provision));
  return jsonb_build_object('status', 'granted', 'administrator', v_existing.id);
end;
$function$
