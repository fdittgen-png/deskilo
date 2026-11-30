-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.revoke_hmrc_connection_v1(p_connection_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  c public.accounting_connections;
begin
  select * into c from public.accounting_connections where id = p_connection_id for update;
  if c.id is null or c.target_id <> 'hmrc_mtd' then raise exception 'unknown connection' using errcode = 'P0002'; end if;
  perform public.hmrc_actor(c.workspace_id, 'revoke');
  if c.revoked_at is not null then return public.accounting_connection_json(c); end if;
  perform public.clear_accounting_credentials(c.id);
  update public.accounting_connections
     set status = 'revoked', status_detail = '', revoked_at = now()
   where id = c.id
  returning * into c;
  return public.accounting_connection_json(c);
end;
$function$
