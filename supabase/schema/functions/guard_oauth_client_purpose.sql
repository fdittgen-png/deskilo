-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.guard_oauth_client_purpose()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare v_client text := lower(new.client_id::text);
begin
  -- Serialize both registries: simultaneous operator registrations cannot
  -- each observe the other table empty and claim the same client.
  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended('deskilo-oauth-purpose:' || v_client, 0));
  if (tg_table_name = 'mcp_clients' and exists (
      select 1 from public.identity_federation_clients where client_id::text = v_client))
    or (tg_table_name = 'identity_federation_clients' and exists (
      select 1 from public.mcp_clients where lower(client_id) = v_client)) then
    raise exception 'oauth client purpose is already reserved';
  end if;
  return new;
end;
$function$
