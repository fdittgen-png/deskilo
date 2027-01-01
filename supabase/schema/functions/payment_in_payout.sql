-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.payment_in_payout(p_payment_ledger_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (select 1 from public.bank_line_recorded_parts r
                  where r.payment_ledger_id = p_payment_ledger_id and r.original_part_id is null
                    and not exists (select 1 from public.bank_line_recorded_parts b where b.original_part_id = r.id));
$function$
