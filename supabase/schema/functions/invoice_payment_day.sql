-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_payment_day(p_invoice_id uuid, p_payment_ledger_id uuid)
 RETURNS timestamp with time zone
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with facts as (
    select w.id as ws, coalesce(nullif(w.timezone, ''), 'UTC') as tz, i.issued_at, le.occurred_on, le.category,
           public.book_local_day(w.id, i.issued_at) as invoice_day,
           -- the VAT of a deposit that was asked falls due with its money, also when that came before the document
           public.deposit_vat_on_receipt(coalesce(nullif(i.legal_snapshot ->> 'seller_country', ''), w.country_code))
             and exists (select 1 from jsonb_array_elements(i.lines) l where l #>> '{commercial,deposit,role}' = 'asked')
           -- and the deposit invoice of an order is made from the very money that came
           or exists (select 1 from public.customer_quote_deposits d where d.invoice_id = i.id and d.payment_ledger_id = le.id) as deposit
      from public.invoices i
      join public.workspaces w on w.id = i.workspace_id
      join public.ledger_entries le on le.id = p_payment_ledger_id
     where i.id = p_invoice_id
  ), counted as (
    select f.*, case when f.deposit then f.occurred_on when f.category = 'payment' then greatest(f.occurred_on, f.invoice_day) end as day from facts f
  )
  select case when c.deposit or c.day > c.invoice_day then (c.day + time '12:00') at time zone c.tz
              -- on the day of the invoice itself, but after it: a statement shows the invoice first
              else greatest((c.day + time '12:00') at time zone c.tz, c.issued_at + make_interval(secs => 0.000001)) end
    from counted c
   where c.occurred_on is not null and c.day < public.workspace_today(c.ws) and not public.payment_day_closed(c.ws, c.day);
$function$
