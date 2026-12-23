-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.match_credit_waits(p_ledger_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (select 1 from public.invoice_match_payments p
                  where p.credit_ledger_id = p_ledger_id
                    and public.invoice_match_event_status_at(p.event_id, 'infinity') = 'pending');
$function$
