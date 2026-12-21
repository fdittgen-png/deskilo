-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.customer_order_header_defaults(p_workspace_id uuid, p_subject uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  select coalesce((select jsonb_strip_nulls(jsonb_build_object('payment_method', m.default_payment_method))
                     from public.members m where m.id = p_subject and m.workspace_id = p_workspace_id), '{}'::jsonb);
$function$
