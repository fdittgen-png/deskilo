-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.interworkspace_hold_source(p_workspace_id uuid, p_source_kind text, p_source_id uuid)
 RETURNS void
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select public.interworkspace_hold_orders(array(select public.interworkspace_orders_of(p_workspace_id, p_source_kind, p_source_id)));
$function$
