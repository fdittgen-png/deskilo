-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.credit_note_refund_due_cents(p_invoice_id uuid)
 RETURNS bigint
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with note as (
    select c.id, c.workspace_id, c.currency, c.issued_at, c.credit_of_invoice_id
      from public.invoices c
     where c.id = p_invoice_id and c.total_cents < 0 and c.voided_at is null and c.settled_by_invoice_id is null
  ), siblings as (
    -- the note itself and every other live credit note of its invoice, each with what is not paid back on it yet
    select c.id, c.issued_at, -c.total_cents - coalesce(abs(r.paid_cents), 0) as open_cents
      from note n
      join public.invoices c
        on c.id = n.id
        or (c.workspace_id = n.workspace_id and c.credit_of_invoice_id = n.credit_of_invoice_id
            and c.total_cents < 0 and c.currency = n.currency
            and c.voided_at is null and c.settled_by_invoice_id is null)
      left join public.invoice_matches r on r.invoice_id = c.id and r.resolution = 'refunded'
  )
  select coalesce((
    select greatest(case
             when o.id is null or o.settled_by_invoice_id is not null then s.open_cents
             else least(s.open_cents,
                        public.invoice_settled_cents(o.id) - o.total_cents
                        - coalesce((select sum(x.open_cents) from siblings x
                                     where (x.issued_at, x.id) > (s.issued_at, s.id)), 0))
           end, 0)
      from note n
      join siblings s on s.id = n.id
      left join public.invoices o on o.id = n.credit_of_invoice_id), 0)::bigint;
$function$
