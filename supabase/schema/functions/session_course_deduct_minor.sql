-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_course_deduct_minor(p_workspace_id uuid, p_course_series_id uuid, p_member_id uuid, p_currency text)
 RETURNS bigint
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(sum(greatest(i.total_cents + coalesce((select sum(c.total_cents) from public.invoices c
           where c.workspace_id = i.workspace_id and c.credit_of_invoice_id = i.id and c.voided_at is null), 0), 0)), 0)::bigint
    from public.session_bookings b
    join public.sessions s on s.workspace_id = b.workspace_id and s.id = b.session_id
    join public.invoices i on i.id = b.paid_ref and i.voided_at is null and i.currency = p_currency
   where b.workspace_id = p_workspace_id and b.member_id = p_member_id and b.paid_kind = 'invoice'
     and b.state in ('booked', 'attended', 'no_show')
     and s.course_series_id = p_course_series_id and s.state = 'scheduled' and s.starts_at > public.business_now(p_workspace_id)
     -- an earlier enrolment that kept its amount keeps the invoice too
     and not public.session_course_keeps_invoice(b.id);
$function$
