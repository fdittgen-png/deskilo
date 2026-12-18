-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_tse_units(p_workspace_id uuid, p_before timestamp with time zone)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  with signed as (
    select t.tss_serial_number serial, t.client_serial_number client, t.till_id, t.signature_algorithm algorithm,
           t.public_key, coalesce(t.time_start, t.time_end) at_start, coalesce(t.time_end, t.time_start) at_end
      from public.counter_tse_transactions t
     where t.workspace_id = p_workspace_id and t.state = 'signed' and t.tss_serial_number is not null
       and coalesce(t.time_end, t.time_start) < p_before),
  units as (
    select serial, min(algorithm) algorithm, min(public_key) public_key, min(at_start) first_use, max(at_end) last_use
      from signed group by serial),
  clients as (
    select serial, client, till_id, min(at_start) first_use, max(at_end) last_use from signed group by serial, client, till_id)
  select jsonb_build_object(
    'units', coalesce((select jsonb_agg(jsonb_build_object('serial', u.serial, 'algorithm', u.algorithm, 'public_key', u.public_key,
        'first_use', u.first_use, 'last_use', u.last_use,
        'replaced_at', (select min(n.first_use) from units n where n.first_use > u.last_use)) order by u.first_use, u.serial)
      from units u), '[]'::jsonb),
    'clients', coalesce((select jsonb_agg(jsonb_build_object('serial', c.serial, 'client', c.client, 'till_id', c.till_id,
        'first_use', c.first_use, 'last_use', c.last_use) order by c.first_use, c.client)
      from clients c), '[]'::jsonb),
    'provider', (select jsonb_build_object('provider', c.provider, 'environment', c.environment, 'connected_at', c.created_datetime)
      from public.counter_tse_connections c where c.workspace_id = p_workspace_id))
$function$
