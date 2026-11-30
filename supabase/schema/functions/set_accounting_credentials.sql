-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.set_accounting_credentials(p_connection_id uuid, p_secrets jsonb, p_patch jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  c public.accounting_connections;
  v_entry record;
  v_status text;
begin
  select * into c from public.accounting_connections where id = p_connection_id for update;
  if c.id is null then raise exception 'unknown connection' using errcode = 'P0002'; end if;
  if c.revoked_at is not null then raise exception 'this connection was revoked' using errcode = 'DKA02'; end if;
  if not public.feature_effective(c.workspace_id,
         case when c.target_id = 'hmrc_mtd' then 'mtdSubmission' else 'accountingConnectors' end) then
    raise exception 'accounting connections are switched off in this space' using errcode = '0A000';
  end if;
  for v_entry in select key, value from jsonb_each(coalesce(p_secrets, '{}'::jsonb)) loop
    perform public.accounting_store_secret(p_connection_id, v_entry.key, v_entry.value #>> '{}');
  end loop;
  v_status := coalesce(p_patch ->> 'status', c.status);
  if v_status = 'revoked' then
    raise exception 'a connection is revoked by its manager' using errcode = '22023';
  end if;
  update public.accounting_connections set
    status = v_status,
    status_detail = coalesce(p_patch ->> 'status_detail', case when v_status = c.status then c.status_detail else '' end),
    remote_tenant_id = coalesce(p_patch ->> 'remote_tenant_id', c.remote_tenant_id),
    scopes = coalesce((select array_agg(x) from jsonb_array_elements_text(p_patch -> 'scopes') x), c.scopes),
    token_expires_at = case when p_patch ? 'token_expires_at'
                            then (p_patch ->> 'token_expires_at')::timestamptz else c.token_expires_at end,
    refresh_expires_at = case when p_patch ? 'refresh_expires_at'
                              then (p_patch ->> 'refresh_expires_at')::timestamptz else c.refresh_expires_at end,
    connected_at = case when v_status = 'connected' and c.status <> 'connected' then now() else c.connected_at end
  where id = p_connection_id
  returning * into c;
  return jsonb_build_object('id', c.id, 'status', c.status);
end;
$function$
