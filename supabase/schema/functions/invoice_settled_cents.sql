-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_settled_cents(p_invoice_id uuid)
 RETURNS bigint
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  return (select (coalesce((select sum(-c.total_cents - coalesce(abs(r.paid_cents), 0))
                      from public.invoices c
                      left join public.invoice_matches r on r.invoice_id = c.id and r.resolution = 'refunded'
                     where c.workspace_id = i.workspace_id and c.credit_of_invoice_id = i.id and c.total_cents < 0
                       and c.currency = i.currency and c.voided_at is null and c.settled_by_invoice_id is null), 0)
          + coalesce((select m.paid_cents from public.invoice_matches m
                       where m.invoice_id = i.id and m.status = 'confirmed'), 0)
          - coalesce((select sum(le.amount_cents) from public.ledger_entries le
                       where le.kind = 'credit' and le.category = 'adjustment'
                         and le.id in (select p.credit_ledger_id from public.invoice_match_payments p
                                        where p.invoice_id = i.id
                                       union
                                       select m.credit_ledger_id from public.invoice_matches m
                                        where m.invoice_id = i.id)), 0))::bigint
    from public.invoices i where i.id = p_invoice_id);
end
$function$
