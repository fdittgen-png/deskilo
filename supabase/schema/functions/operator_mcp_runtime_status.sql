CREATE OR REPLACE FUNCTION public.operator_mcp_runtime_status()
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object(
    'installation_id', public.installation_id(),
    'enabled', r.enabled,
    'epoch', r.epoch,
    'administrators', (select count(*) from public.database_administrators
                        where installation_id = public.installation_id() and status = 'active'),
    'eligible_users', (select count(*) from public.mcp_eligibility_grants
                        where installation_id = public.installation_id() and status = 'active'
                          and expires_at > now()),
    'active_connections', (select count(*) from public.mcp_connections
                            where installation_id = public.installation_id() and status = 'active'),
    'identity_authority', (select jsonb_build_object('kind', kind, 'issuer', issuer)
                             from public.identity_authority))
  from public.mcp_runtime r;
$function$
