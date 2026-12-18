-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_dsfinvk_transfer_tse(p_workspace_id uuid, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  select public.counter_tse_block(t) from public.counter_tse_transactions t
   where t.workspace_id = p_workspace_id and t.transfer_request_id = p_request_id and t.state in ('signed', 'failed')
$function$
