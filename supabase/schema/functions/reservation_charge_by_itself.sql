-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.reservation_charge_by_itself(p_charge reservation_charges)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (select 1 from public.reservations r where r.id = p_charge.reservation_id and r.rented)
      or exists (select 1 from public.members m where m.id = p_charge.member_id and m.status = 'customer')
      or exists (select 1 from public.invoices i
                  where i.workspace_id = p_charge.workspace_id and i.member_id = p_charge.member_id and i.period = p_charge.period
                    and i.kind in ('full', 'usage') and i.credit_of_invoice_id is null and i.voided_at is null
                    and not i.lines @> jsonb_build_array(jsonb_build_object('reservation_charge_id', p_charge.id))
                    and public.reservation_charge_had_own_invoice(p_charge));
$function$
