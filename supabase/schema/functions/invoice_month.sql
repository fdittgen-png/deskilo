-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_month(p_period text, p_credit_of uuid, p_issued_at timestamp with time zone, p_timezone text)
 RETURNS text
 LANGUAGE sql
 STABLE
AS $function$
  select case when p_credit_of is null and p_period <> '' then p_period
              else to_char(p_issued_at at time zone p_timezone, 'YYYY-MM') end
$function$
