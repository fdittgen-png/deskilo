-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.set_accounting_credentials_leased(p_connection_id uuid, p_holder text, p_secrets jsonb, p_patch jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  c public.accounting_connections;
begin
  select * into c from public.accounting_connections where id = p_connection_id for update;
  if c.id is null then raise exception 'unknown connection' using errcode = 'P0002'; end if;
  if c.refresh_lease_holder is distinct from p_holder or c.refresh_lease_until is null
     or c.refresh_lease_until < now() then
    raise exception 'the refresh lease of this connection is no longer yours' using errcode = '55P03';
  end if;
  return public.set_accounting_credentials(p_connection_id, p_secrets, p_patch);
end;
$function$
