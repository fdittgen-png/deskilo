-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.payment_bank_facts(p_workspace_id uuid, p_invoice_id uuid, p_payment_ledger_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce((
    select jsonb_build_object('value_date', min(l.value_date))
           || case when min(l.reference) <> '' then jsonb_build_object('bank_reference', min(l.reference)) else '{}'::jsonb end
      from public.bank_statement_lines l
     where l.workspace_id = p_workspace_id and (l.payment_ledger_id = p_payment_ledger_id
            or l.id = (select r.line_id from public.bank_line_receipts r where r.payment_ledger_id = p_payment_ledger_id))
       -- a payment named only by an old match never carried them
       and exists (select 1 from public.invoice_match_payments p
                    where p.workspace_id = p_workspace_id and p.invoice_id = p_invoice_id and p.payment_ledger_id = p_payment_ledger_id)
    having count(*) = 1), '{}'::jsonb);
$function$
