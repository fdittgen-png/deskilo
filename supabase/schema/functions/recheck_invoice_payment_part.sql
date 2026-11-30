-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.recheck_invoice_payment_part()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform 1 from public.invoices
    where id = (new.payload ->> 'invoice_id')::uuid for update;
  if coalesce(new.payload ->> 'additional', 'false') = 'true' and exists (
    select 1 from public.invoice_match_payments jr
     where jr.event_id = new.id
       and ((jr.resolution = 'exact'
             and jr.amount_cents <> public.invoice_still_due_cents(jr.invoice_id))
         or (jr.resolution = 'under_accepted'
             and jr.amount_cents >= public.invoice_still_due_cents(jr.invoice_id)))) then
    raise exception 'the invoice changed while this part waited for approval'
      using errcode = '22023';
  end if;
  return new;
end;
$function$
