-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.reservation_charge_month_invoice(p_charge reservation_charges, p_at timestamp with time zone DEFAULT 'infinity'::timestamp with time zone)
 RETURNS uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select i.id
    from public.invoices i
    join public.ledger_entries le on le.id = p_charge.ledger_charge_id
   where i.workspace_id = p_charge.workspace_id and i.member_id = p_charge.member_id and i.period = p_charge.period
     and i.kind in ('full', 'usage') and i.credit_of_invoice_id is null
     and i.issued_at >= le.created_at and i.issued_at < p_at
     and (i.voided_at is null or i.voided_at >= p_at)
     and (i.lines @> jsonb_build_array(jsonb_build_object('reservation_charge_id', p_charge.id))
          or not public.reservation_charge_had_own_invoice(p_charge))
   order by i.issued_at desc, i.id limit 1;
$function$
