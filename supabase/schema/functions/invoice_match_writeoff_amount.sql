-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_match_writeoff_amount()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.invoice_writeoff_waiting_refused(new.invoice_id);
  new.writeoff_cents := public.invoice_still_due_cents(new.invoice_id);
  return new;
end
$function$
