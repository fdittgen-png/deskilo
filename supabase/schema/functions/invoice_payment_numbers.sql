-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_payment_numbers(p_workspace_id uuid, p_invoices jsonb)
 RETURNS TABLE(invoice_id uuid, day date, part bigint)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with ws as (
    select coalesce(nullif(w.timezone, ''), 'UTC') as tz from public.workspaces w where w.id = p_workspace_id
  ), own as materialized (
    select x.invoice_id, x.matched_at as paid_at, x.created_datetime, x.id
      from public.invoice_match_payments x
     where x.workspace_id = p_workspace_id and p_invoices ? x.invoice_id::text
    union all
    select r.invoice_id, r.paid_at, r.created_datetime, r.id
      from public.credit_note_refunds r
     where r.workspace_id = p_workspace_id and r.status = 'confirmed' and p_invoices ? r.invoice_id::text
  ), paid as (
    select own.* from own
    union all
    select h.invoice_id, h.paid_at, p.created_datetime, p.id
      from public.invoice_payment_shares(p_workspace_id) h
      left join public.invoice_match_payments p
        on p.invoice_id = h.payer_id and p.payment_ledger_id = h.payment_ledger_id
     where h.grouped and h.cents > 0 and p_invoices ? h.invoice_id::text
       and not exists (select 1 from own where own.invoice_id = h.invoice_id)
  )
  select paid.invoice_id, (paid.paid_at at time zone ws.tz)::date,
         row_number() over (partition by paid.invoice_id order by paid.created_datetime nulls first, paid.id)
    from paid cross join ws;
$function$
