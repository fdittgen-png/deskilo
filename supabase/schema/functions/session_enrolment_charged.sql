-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_enrolment_charged(p_enrolment_id uuid)
 RETURNS SETOF uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select i.id
    from public.session_enrolments e
    join public.invoices i on i.workspace_id = e.workspace_id and i.voided_at is null
     and (e.paid_kind = 'invoice' and i.id = e.paid_ref
          or i.id in (select b.paid_ref from public.session_bookings b where b.enrolment_id = e.id and b.paid_kind = 'invoice'))
   where e.id = p_enrolment_id and e.price_minor is not null
     and i.total_cents + coalesce((select sum(c.total_cents) from public.invoices c
           where c.workspace_id = i.workspace_id and c.credit_of_invoice_id = i.id and c.voided_at is null), 0) > 0
   order by i.id;
$function$
