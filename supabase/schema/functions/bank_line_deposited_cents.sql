-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.bank_line_deposited_cents(p_line_id uuid)
 RETURNS bigint
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  -- what a movement carries that is in the books already: cash brought to the bank, card takings, payments recorded by hand
  select (coalesce((select sum(m.amount_cents) from public.till_deposit_matches m where m.line_id = p_line_id), 0)
          + coalesce((select sum(c.amount_cents) from public.till_card_matches c where c.line_id = p_line_id), 0)
          + coalesce((select sum(r.amount_cents) from public.bank_line_recorded_parts r where r.line_id = p_line_id), 0))::bigint;
$function$
