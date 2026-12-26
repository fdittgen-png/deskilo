-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.customer_order_line_tracking(o customer_orders, r customer_order_revisions)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select case when public.feature_effective(o.workspace_id, 'goodsDelivery') is not true or o.order_type = 'return' then '{}'::jsonb
              when r.frozen ? 'line_tracking' then
                jsonb_build_object('line_tracking', r.frozen -> 'line_tracking', 'line_tracking_frozen', true)
              when r.superseded_at is not null then '{}'::jsonb
              else jsonb_build_object('line_tracking', public.document_lines_tracking(o.workspace_id, r.lines),
                                      'line_tracking_frozen', false) end
$function$
