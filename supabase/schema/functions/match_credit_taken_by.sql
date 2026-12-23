-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.match_credit_taken_by(p_event_id uuid)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select i.number
    from public.invoice_match_payments p
    join public.ledger_entries le on le.id = p.credit_ledger_id
    join public.invoices i on i.workspace_id = le.workspace_id
   where p.event_id = p_event_id
     and (exists (select 1 from public.invoice_match_payments u where u.payment_ledger_id = le.id and u.invoice_id = i.id)
          or (le.allocation_mode = 'legacy' and i.member_id = le.member_id and i.period = le.period and i.voided_at is null
              and i.issued_at > le.created_at
              and i.lines @> jsonb_build_array(jsonb_build_object('kind', le.category, 'label', le.description))))
   order by i.issued_at, i.id
   limit 1;
$function$
