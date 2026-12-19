-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.bank_line_facts(p_workspace_id uuid, p_invoice_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  with lines as (
    select l.value_date, l.reference
      from public.bank_statement_lines l
     where l.workspace_id = p_workspace_id
       and ((l.payment_ledger_id is not null
             and l.payment_ledger_id in (
                   select pay.payment_ledger_id
                     from public.invoice_match_payments pay
                    where pay.workspace_id = p_workspace_id and pay.invoice_id = p_invoice_id))
            -- BK1 (#5204): the movement out that paid back a refunded credit note names it.
            or (l.amount_cents < 0 and l.invoice_id = p_invoice_id))
  )
  select case when (select count(*) from lines) = 1 then
    (select jsonb_build_object('value_date', value_date)
            || case when reference <> '' then jsonb_build_object('bank_reference', reference) else '{}'::jsonb end
       from lines)
  else '{}'::jsonb end;
$function$
