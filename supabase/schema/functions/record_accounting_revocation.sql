-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.record_accounting_revocation(p_connection_id uuid, p_outcome text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  c public.accounting_connections;
begin
  if coalesce(p_outcome, '') not in ('revoked', 'failed', 'not_supported') then
    raise exception 'a revocation outcome is revoked, failed or not_supported' using errcode = '22023';
  end if;
  select * into c from public.accounting_connections where id = p_connection_id for update;
  if c.id is null then raise exception 'unknown connection' using errcode = 'P0002'; end if;
  if c.revoked_at is null then
    raise exception 'the connection is revoked here before the target is asked' using errcode = '22023';
  end if;
  update public.accounting_connections
     set remote_revocation = p_outcome, remote_revocation_at = now()
   where id = c.id
  returning * into c;
  return public.accounting_connection_json(c);
end;
$function$
