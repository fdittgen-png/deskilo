-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.reservation_charge_own_invoice_at(p_charge reservation_charges, p_at timestamp with time zone)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (select 1 from public.invoices x
                  where x.workspace_id = p_charge.workspace_id and x.member_id = p_charge.member_id
                    and x.credit_of_invoice_id is null
                    and x.issued_at <= p_at and (x.voided_at is null or x.voided_at > p_at)
                    and x.lines @> jsonb_build_array(jsonb_build_object('commercial',
                          jsonb_build_object('reservation_charge_id', p_charge.id))));
$function$
