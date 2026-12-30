-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.remote_order_check(p_id uuid, p_reason text)
 RETURNS void
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
  update public.remote_orders set state = 'check', reason = left(p_reason, 60), acted_at = public.business_now(workspace_id), seen_at = null, seen_by = null
   where id = p_id and state <> 'check'
$function$
