-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.deposit_payment_day()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_at timestamptz;
begin
  select (le.occurred_on + time '12:00') at time zone coalesce(nullif(w.timezone, ''), 'UTC') into v_at
    from public.invoices i
    join public.workspaces w on w.id = i.workspace_id
    join public.ledger_entries le on le.id = new.payment_ledger_id
   where i.id = new.invoice_id and le.occurred_on < public.workspace_today(w.id)
     and public.deposit_vat_on_receipt(coalesce(nullif(i.legal_snapshot ->> 'seller_country', ''), w.country_code))
     and exists (select 1 from jsonb_array_elements(i.lines) l where l #>> '{commercial,deposit,role}' = 'asked')
     and not public.book_period_closed(w.id, le.occurred_on);
  new.matched_at := coalesce(v_at, new.matched_at);
  return new;
end
$function$
