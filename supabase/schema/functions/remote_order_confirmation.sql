-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.remote_order_confirmation(o remote_orders)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select jsonb_build_object('order_ref', o.order_ref, 'fingerprint', o.fingerprint, 'lines', coalesce((
    select jsonb_agg((e -> 'choice') - 'by' - 'at' || jsonb_build_object('id', e -> 'id') order by i)
      from jsonb_array_elements(o.lines) with ordinality x(e, i) where e ? 'choice'), '[]'))
$function$
