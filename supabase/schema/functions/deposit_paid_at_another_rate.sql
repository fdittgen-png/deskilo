-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.deposit_paid_at_another_rate(p_invoice_id uuid, p_rate_id uuid, p_day date, p_percent numeric)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (
    select 1 from public.invoices i
      join public.workspaces w on w.id = i.workspace_id
     cross join lateral public.vat_tax_point_policy_on(coalesce(nullif(i.legal_snapshot ->> 'seller_country', ''), w.country_code), public.business_country_day(w.id)) p
     cross join lateral (
       select coalesce(le.occurred_on, (m.matched_at at time zone coalesce(nullif(w.timezone, ''), 'UTC'))::date) as day
         from (select x.matched_at, x.payment_ledger_id from public.invoice_match_payments x where x.invoice_id = i.id
               union all
               select y.matched_at, y.payment_ledger_id from public.invoice_matches y
                where y.invoice_id = i.id and not exists (select 1 from public.invoice_match_payments x where x.invoice_id = i.id)) m
         left join public.ledger_entries le on le.id = m.payment_ledger_id
       union all
       select a.completed_on from public.invoice_paid_answer(i.id) a where a.collected) paid
     where i.id = p_invoice_id and p.standard = 'receipt' and coalesce(i.legal_snapshot ->> 'vat_exigibility', 'payment') <> 'invoice'
       and paid.day > p_day and public.vat_rate_percent_at(p_rate_id, paid.day) <> p_percent)
$function$
