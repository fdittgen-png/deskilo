-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.bank_refund_facts(p_workspace_id uuid, p_invoice_id uuid, p_refund_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(
    (select jsonb_build_object('value_date', l.value_date)
            || case when l.reference <> '' then jsonb_build_object('bank_reference', l.reference) else '{}'::jsonb end
       from public.bank_statement_lines l
      where l.workspace_id = p_workspace_id and l.refund_id = p_refund_id),
    -- a movement that holds what was paid before the parts is not this part's
    case when exists (select 1 from public.credit_note_refunds r
                        join public.invoice_matches x on x.invoice_id = r.invoice_id
                       where r.invoice_id = p_invoice_id and r.status = 'confirmed'
                       group by x.paid_cents having x.paid_cents > sum(r.amount_cents)) then '{}'::jsonb
         else public.bank_line_facts(p_workspace_id, p_invoice_id) end);
$function$
