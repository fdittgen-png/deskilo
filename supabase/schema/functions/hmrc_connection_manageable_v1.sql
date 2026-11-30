-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.hmrc_connection_manageable_v1(p_connection_id uuid, p_purpose text DEFAULT 'work'::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  c public.accounting_connections;
begin
  select * into c from public.accounting_connections where id = p_connection_id;
  if c.id is null or c.target_id <> 'hmrc_mtd' then raise exception 'unknown connection' using errcode = 'P0002'; end if;
  perform public.hmrc_actor(c.workspace_id, coalesce(p_purpose, 'work'));
  if c.revoked_at is not null then raise exception 'this connection was revoked' using errcode = 'DKA02'; end if;
  return jsonb_build_object('id', c.id, 'workspace_id', c.workspace_id, 'target_id', c.target_id,
                            'auth_kind', c.auth_kind, 'status', c.status);
end;
$function$
