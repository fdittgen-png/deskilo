-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_tse_client_v1(p_workspace_id uuid, p_till_id uuid, p_client_id uuid, p_serial text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  insert into public.counter_tse_clients (workspace_id, till_id, client_id, serial_number)
  values (p_workspace_id, p_till_id, p_client_id, nullif(p_serial, ''))
  on conflict (workspace_id, till_id) do update set serial_number = coalesce(excluded.serial_number, public.counter_tse_clients.serial_number);
  return (select jsonb_build_object('till_id', c.till_id, 'client_id', c.client_id, 'serial_number', c.serial_number)
            from public.counter_tse_clients c where c.workspace_id = p_workspace_id and c.till_id = p_till_id);
end;
$function$
