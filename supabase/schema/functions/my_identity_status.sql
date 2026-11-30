-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.my_identity_status()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_caller uuid := auth.uid();
  v_installation uuid;
  v_authority public.identity_authority;
  v_binding public.identity_bindings;
begin
  if v_caller is null then
    raise exception 'not authenticated';
  end if;
  select installation_id into v_installation from public.installation_identity;
  select * into v_authority from public.identity_authority;
  select * into v_binding from public.identity_bindings
   where local_user_id = v_caller and status = 'active';
  if v_binding.id is not null then
    return jsonb_build_object(
      'status', 'verified', 'installation_id', v_installation,
      'issuer', v_binding.issuer, 'verified_via', v_binding.verified_via,
      'bound_at', v_binding.bound_at);
  end if;
  if v_authority.kind is null then
    return jsonb_build_object('status', 'unavailable',
      'installation_id', v_installation, 'reason', 'no_authority');
  end if;
  return jsonb_build_object('status', 'unlinked',
    'installation_id', v_installation, 'issuer', v_authority.issuer);
end;
$function$
