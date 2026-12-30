-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_part_dated()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if new.booked_at is not null or new.matched_at < public.business_now(new.workspace_id)
     or exists (select 1 from public.events e where e.id = new.event_id and e.status = 'pending') then
    return new;
  end if;
  new.matched_at := coalesce(public.invoice_payment_day(new.invoice_id, new.payment_ledger_id), new.matched_at);
  -- the clock, not the transaction: two parts entered in one go keep their order
  new.booked_at := clock_timestamp(); -- real time: the order of entry
  return new;
end
$function$
