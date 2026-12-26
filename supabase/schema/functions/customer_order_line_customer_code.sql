-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.customer_order_line_customer_code(o customer_orders, r customer_order_revisions)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select case when not public.customer_item_codes_on(o.workspace_id) then '{}'::jsonb
              when r.frozen ? 'line_customer_code' then
                jsonb_build_object('line_customer_code', r.frozen -> 'line_customer_code', 'line_customer_code_frozen', true)
              when r.status <> 'draft' then '{}'::jsonb
              else jsonb_build_object('line_customer_code',
                                      public.document_lines_customer_code(o.workspace_id, o.subject_member_id, r.lines),
                                      'line_customer_code_frozen', false) end
$function$
