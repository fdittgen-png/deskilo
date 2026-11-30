-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.accounting_connection_json(c accounting_connections)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object(
    'id', c.id, 'issuer_site_id', c.issuer_site_id, 'target_id', c.target_id,
    'auth_kind', c.auth_kind, 'remote_tenant_id', c.remote_tenant_id,
    'display_name', c.display_name, 'status', c.status, 'status_detail', c.status_detail,
    'scopes', to_jsonb(c.scopes), 'connected_at', c.connected_at,
    'token_expires_at', c.token_expires_at, 'refresh_expires_at', c.refresh_expires_at,
    'revoked_at', c.revoked_at,
    'remote_revocation', c.remote_revocation, 'remote_revocation_at', c.remote_revocation_at,
    'secrets_set', public.accounting_secret_keys(c.id),
    'delivered', exists (select 1 from public.accounting_deliveries d where d.connection_id = c.id),
    'maps', coalesce((select jsonb_agg(jsonb_build_object(
                         'id', m.id, 'kind', m.map_kind, 'key', m.map_key, 'remote_id', m.remote_id,
                         'remote_code', m.remote_code, 'remote_name', m.remote_name,
                         'local_id', m.local_id, 'local_state', public.accounting_map_local_state(m.workspace_id, m.map_kind, m.local_id))
                       order by m.map_kind, m.map_key)
                       from public.accounting_maps m where m.connection_id = c.id), '[]'::jsonb));
$function$
