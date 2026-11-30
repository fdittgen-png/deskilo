-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.identity_status_linked_targets(p_user uuid)
 RETURNS SETOF uuid
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if to_regclass('auth.oauth_consents') is null then
    return;
  end if;
  return query execute
    'select distinct c.target_installation_id
       from auth.oauth_consents oc
       join public.identity_federation_clients c on c.client_id::text = oc.client_id::text
       join public.enrolled_installations e on e.installation_id = c.target_installation_id
      where oc.user_id = $1 and oc.revoked_at is null and c.enabled and e.enabled'
    using p_user;
end;
$function$
