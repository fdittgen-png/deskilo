-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoiced_in(p_workspace_id uuid, p_from text, p_to text)
 RETURNS TABLE(id uuid, month text, member_id uuid, kind text, total_cents integer, currency text, lines jsonb, vat_totals jsonb, issued_at timestamp with time zone, last_change_at timestamp with time zone)
 LANGUAGE sql
 STABLE
AS $function$
  -- What the figures read of an invoice comes with it, so that none of them looks for the invoice a second time.
  -- The two halves of invoice_month, each found through an index: by the billing month, and by the moment of issue
  select i.id, i.period, i.member_id, i.kind, i.total_cents, i.currency, i.lines, i.vat_totals, i.issued_at,
         i.modified_datetime -- real time: when a figure last changed is evidence
    from public.invoices i
   where i.workspace_id = p_workspace_id and i.voided_at is null and i.kind <> 'settlement'
     and i.credit_of_invoice_id is null and i.period between p_from and p_to
  union all
  select i.id, public.invoice_month(i.period, i.credit_of_invoice_id, i.issued_at, coalesce(nullif(w.timezone, ''), 'UTC')),
         i.member_id, i.kind, i.total_cents, i.currency, i.lines, i.vat_totals, i.issued_at,
         i.modified_datetime -- real time: as above
    from public.workspaces w
    join public.invoices i on i.workspace_id = w.id
     and i.issued_at >= to_date(p_from, 'YYYY-MM')::timestamp at time zone coalesce(nullif(w.timezone, ''), 'UTC')
     and i.issued_at < (to_date(p_to, 'YYYY-MM') + make_interval(months => 1)) at time zone coalesce(nullif(w.timezone, ''), 'UTC')
   where w.id = p_workspace_id and i.voided_at is null and i.kind <> 'settlement'
     and (i.credit_of_invoice_id is not null or i.period is null or i.period = '')
     and not exists (select 1 from public.invoices o where o.id = i.credit_of_invoice_id and o.voided_at is not null)
$function$
