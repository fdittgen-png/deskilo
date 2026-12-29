-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.accounting_entry_off_bank(p_workspace_id uuid, p_kind text, p_number text, p_day date)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select p_kind like 'till\_%' or (p_kind = 'receipt' and exists (
    select 1
      from public.invoices i
      join public.workspaces w on w.id = i.workspace_id
      cross join lateral (
        select coalesce(range_agg(daterange(bp.period_from, bp.period_to, '[]')) filter (where bp.days_in_utc), '{}') as utc_days,
               coalesce(bool_or(bp.receipts_summed and bp.reopened_at is null and p_day between bp.period_from and bp.period_to), false) as summed
          from public.book_periods bp where bp.workspace_id = p_workspace_id) b
      cross join lateral public.invoice_payments_standing(p_workspace_id, array[i.id, i.settled_by_invoice_id]) s
      cross join lateral (select public.posting_day(s.paid_at, coalesce(nullif(w.timezone, ''), 'UTC'), b.utc_days) as day) d
     where i.workspace_id = p_workspace_id and i.number = p_number and s.moved_money
       and ((d.day = p_day and public.till_receipt_split(p_workspace_id, s.invoice_id, s.payment_ledger_id, p_day, 0, s.cents) <> '[]'::jsonb)
         -- One entry can hold several payments through a provider: a credit note's, and those of a period filed as one sum.
         or ((d.day = p_day or i.total_cents < 0 or (b.summed and d.day <= p_day)) and s.invoice_id = i.id
             and exists (select 1 from public.payment_intents pi
                          where pi.ledger_entry_id = s.payment_ledger_id and pi.status in ('captured', 'reversed'))))));
$function$
