-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_part_dated_on_approval()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  update public.invoice_match_payments p
     set matched_at = coalesce(public.invoice_payment_day(p.invoice_id, p.payment_ledger_id), public.business_now(p.workspace_id)), booked_at = clock_timestamp()
   where p.event_id = new.id and p.booked_at is null;
  return null;
end
$function$
