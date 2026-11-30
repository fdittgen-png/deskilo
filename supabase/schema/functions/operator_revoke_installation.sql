-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.operator_revoke_installation(p_installation_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_enabled boolean;
begin
  perform pg_advisory_xact_lock(hashtextextended('enrolled_installations', 2562));
  select enabled into v_enabled from public.enrolled_installations
   where installation_id = p_installation_id;
  if v_enabled is null then
    raise exception 'installation % is not enrolled here', p_installation_id
      using errcode = 'P0002';
  end if;
  if not v_enabled then
    return jsonb_build_object('installation_id', p_installation_id, 'status', 'revoked',
                              'unchanged', true);
  end if;
  update public.enrolled_installations
     set enabled = false, accepting_new_workspaces = false, revoked_at = now()
   where installation_id = p_installation_id;
  insert into public.database_authority_audit (installation_id, action, actor, detail)
  values (public.installation_id(), 'installation_enrolment_revoked', 'operator',
          jsonb_build_object('enrolled_installation_id', p_installation_id));
  return jsonb_build_object('installation_id', p_installation_id, 'status', 'revoked',
                            'unchanged', false);
end;
$function$
