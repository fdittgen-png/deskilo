-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.bank_line_left_cents(l bank_statement_lines)
 RETURNS bigint
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select case when l.amount_cents >= 0 then 0::bigint else
    -l.amount_cents::bigint
      - coalesce((select p.amount_cents from public.outgoing_payments p where p.id = l.outgoing_payment_id), 0)
      - coalesce((select sum(b.amount_cents) from public.bank_line_payments b where b.line_id = l.id), 0) end;
$function$
