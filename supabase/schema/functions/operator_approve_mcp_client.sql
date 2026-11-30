-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.operator_approve_mcp_client(p_client_id text, p_name text, p_active boolean DEFAULT true)
 RETURNS jsonb
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  insert into public.mcp_clients (client_id, name, status)
  values (p_client_id, p_name, case when p_active then 'active' else 'revoked' end)
  on conflict (client_id) do update set name = excluded.name, status = excluded.status
  returning jsonb_build_object('client_id', client_id, 'status', status);
$function$
