-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.recorded_payments_open(p_workspace_id uuid, p_from date, p_to date)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(jsonb_agg(jsonb_build_object(
             'payment_id', le.id, 'amount_cents', le.amount_cents, 'paid_on', le.occurred_on, 'method', coalesce(e.payload ->> 'method', ''),
             'payer', coalesce(nullif(m.managed_name, ''),
                               (select public.profile_full_name(pr) from public.profiles pr where pr.id = m.user_id and not public.member_profile_closed(m.id)), ''),
             'invoice_numbers', coalesce((select jsonb_agg(i.number order by i.issued_at nulls last, i.number)
                                            from public.invoice_match_payments p join public.invoices i on i.id = p.invoice_id
                                           where p.payment_ledger_id = le.id), '[]'::jsonb))
           order by le.occurred_on, le.created_at, le.id), '[]'::jsonb)
    from public.ledger_entries le
    join public.events e on e.id = le.event_id
    join public.members m on m.id = le.member_id
   where le.workspace_id = p_workspace_id and le.kind = 'credit' and le.category = 'payment' and le.amount_cents > 0
     and le.occurred_on between p_from and p_to and e.type = 'payment' and coalesce(e.payload ->> 'method', '') <> 'cash'
     and not exists (select 1 from public.payment_intents x where x.ledger_entry_id = le.id)
     and not exists (select 1 from public.bank_statement_lines l where l.payment_ledger_id = le.id)
     and not exists (select 1 from public.bank_line_receipts r where r.payment_ledger_id = le.id)
     and not exists (select 1 from public.ledger_credit_moves v where v.from_credit_id = le.id or v.reversal_ledger_id = le.id)
     and not public.payment_in_payout(le.id);
$function$
