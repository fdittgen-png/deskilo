-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_line_due_at_delivery(p_line jsonb)
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select coalesce(case p_line #>> '{commercial,deposit,role}'
                    when 'asked' then false
                    when 'deducted' then p_line #>> '{commercial,deposit,for}' = 'goods'
                    else p_line #>> '{commercial,supply}' = 'goods' end, false)
$function$
