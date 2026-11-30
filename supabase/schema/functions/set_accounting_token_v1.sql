-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.set_accounting_token_v1(p_connection_id uuid, p_token text, p_remote_tenant_id text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  c public.accounting_connections;
  v_me uuid;
begin
  select * into c from public.accounting_connections where id = p_connection_id for update;
  if c.id is null then raise exception 'unknown connection' using errcode = 'P0002'; end if;
  v_me := public.accounting_connector_actor(c.workspace_id, 'manageBilling');
  if c.revoked_at is not null then raise exception 'this connection was revoked' using errcode = 'DKA02'; end if;
  if c.auth_kind <> 'token' then
    raise exception 'this target is connected by signing in to it, not by a token' using errcode = 'DKA03';
  end if;
  -- The company of a token is the one the manager named: once the
  -- connection delivered, a token for another company could reach it under
  -- the same label. Only a token for the recorded company replaces it
  -- (#2370); another one is revoked and connected again, which finds its
  -- deliveries again when the company is the same.
  if exists (select 1 from public.accounting_deliveries d where d.connection_id = c.id)
     and (btrim(coalesce(c.remote_tenant_id, '')) = ''
          or btrim(coalesce(p_remote_tenant_id, '')) <> btrim(c.remote_tenant_id)) then
    raise exception 'this connection has delivered: revoke it and connect again' using errcode = 'DKA02';
  end if;
  if char_length(btrim(coalesce(p_token, ''))) not between 8 and 4000 then
    raise exception 'paste the whole token' using errcode = 'DKA03';
  end if;
  perform public.accounting_store_secret(c.id, 'access_token', btrim(p_token));
  update public.accounting_connections
     set status = 'connected', status_detail = '', connected_at = now(), connected_by_member_id = v_me,
         remote_tenant_id = coalesce(nullif(btrim(coalesce(p_remote_tenant_id, '')), ''), c.remote_tenant_id)
   where id = c.id
  returning * into c;
  return public.accounting_connection_json(c);
end;
$function$
