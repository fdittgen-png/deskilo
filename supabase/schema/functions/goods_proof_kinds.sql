-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.goods_proof_kinds(p_way text, p_alone boolean)
 RETURNS text[]
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select case when p_way = 'export' then array['exit_certificate', 'other_accepted']
              else array['transport', 'carrier_invoice', 'insurance', 'payment', 'authority', 'warehouse', 'customer_statement']
                   || case when p_alone then array['arrival_confirmation'] else '{}' end end;
$function$
