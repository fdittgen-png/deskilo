-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.interworkspace_change_moment(p_change interworkspace_changes, p_order interworkspace_orders)
 RETURNS timestamp with time zone
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select case when public.workspace_was_dated(p_order.workspace_id) or public.workspace_was_dated(p_order.buyer_workspace_id)
              then p_change.created_datetime -- real time: only the evidence puts what two businesses said in one order
              else p_change.made_at end
$function$
