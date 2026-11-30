-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.accounting_connection_manageable_v1(p_connection_id uuid, p_purpose text DEFAULT 'work'::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  c public.accounting_connections;
begin
  select * into c from public.accounting_connections where id = p_connection_id;
  if c.id is null then raise exception 'unknown connection' using errcode = 'P0002'; end if;
  if c.target_id = 'hmrc_mtd' then raise exception 'an HMRC connection has its own doors' using errcode = '22023'; end if;
  if coalesce(p_purpose, 'work') in ('revoke', 'settle') then
    perform public.accounting_connector_member(c.workspace_id, 'manageBilling');
  else
    perform public.accounting_connector_actor(c.workspace_id, 'manageBilling');
  end if;
  if c.revoked_at is not null then raise exception 'this connection was revoked' using errcode = 'DKA02'; end if;
  return jsonb_build_object('id', c.id, 'workspace_id', c.workspace_id, 'target_id', c.target_id,
                            'auth_kind', c.auth_kind, 'status', c.status);
end;
$function$
