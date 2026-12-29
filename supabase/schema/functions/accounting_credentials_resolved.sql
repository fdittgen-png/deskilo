-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.accounting_credentials_resolved(p_connection_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'vault'
AS $function$
declare
  c public.accounting_connections;
begin
  select * into c from public.accounting_connections where id = p_connection_id;
  if c.id is null then return null; end if;
  perform public.refuse_outside_with_chosen_date(c.workspace_id, 'accounting');
  return jsonb_build_object(
    'id', c.id, 'workspace_id', c.workspace_id, 'issuer_site_id', c.issuer_site_id,
    'target_id', c.target_id, 'auth_kind', c.auth_kind, 'status', c.status,
    'remote_tenant_id', c.remote_tenant_id, 'revoked', c.revoked_at is not null,
    'token_expires_at', c.token_expires_at, 'refresh_expires_at', c.refresh_expires_at,
    'secrets', coalesce((
      select jsonb_object_agg(substr(s.name, char_length(public.accounting_secret_name(c.id, '')) + 1),
                              s.decrypted_secret)
        from vault.decrypted_secrets s
       where s.name like public.accounting_secret_name(c.id, '') || '%'), '{}'::jsonb));
end;
$function$
