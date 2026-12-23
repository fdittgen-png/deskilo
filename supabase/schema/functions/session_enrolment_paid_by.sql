-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_enrolment_paid_by(p_enrolment_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object('kind', 'invoice', 'invoice_id', i.id, 'number', i.number,
                            'credited', i.total_cents + coalesce((select sum(c.total_cents) from public.invoices c
                              where c.workspace_id = i.workspace_id and c.credit_of_invoice_id = i.id
                                and c.voided_at is null), 0) <= 0)
    from public.session_enrolments e join public.invoices i on i.id = e.paid_ref
   where e.id = p_enrolment_id and e.paid_kind = 'invoice' and i.voided_at is null;
$function$
