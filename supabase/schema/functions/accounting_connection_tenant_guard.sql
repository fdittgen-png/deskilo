-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.accounting_connection_tenant_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if old.remote_tenant_id <> '' and new.remote_tenant_id is distinct from old.remote_tenant_id
     and (exists (select 1 from public.accounting_deliveries d where d.connection_id = old.id)
          or exists (select 1 from public.accounting_maps m where m.connection_id = old.id)) then
    raise exception 'this connection already delivered or mapped for its company: connect the other company as a new connection'
      using errcode = '23514';
  end if;
  if new.issuer_site_id is distinct from old.issuer_site_id or new.target_id is distinct from old.target_id
     or new.workspace_id is distinct from old.workspace_id then
    raise exception 'a connection keeps its issuer and its target' using errcode = '23514';
  end if;
  return new;
end;
$function$
