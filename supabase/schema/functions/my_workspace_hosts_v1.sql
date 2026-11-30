-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.my_workspace_hosts_v1()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.mcp_require_native();
  return jsonb_build_object(
    'here_hosts', exists (select 1 from public.installation_identity
                           where 'workspace_host' = any (roles)),
    'hosts', coalesce((
      select jsonb_agg(jsonb_build_object(
               'installation_id', e.installation_id,
               'origin', e.origin,
               'publishable_key', e.publishable_key,
               'state', (case
                 when not e.accepting_new_workspaces then 'not_accepting'
                 when not exists (select 1 from public.identity_federation_clients c
                                   where c.target_installation_id = e.installation_id
                                     and c.enabled) then 'unverified'
                 else 'available' end))
             order by e.origin collate "C")
        from public.enrolled_installations e
       where e.enabled), '[]'::jsonb));
end;
$function$
