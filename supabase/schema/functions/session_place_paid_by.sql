-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_place_paid_by(p_booking_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(
    (select jsonb_build_object('kind', e.product ->> 'kind', 'name', e.product ->> 'name',
                               'left', case when e.unit = 'session' then e.sessions_left end)
       from public.session_entitlement_uses u join public.session_entitlements e on e.id = u.entitlement_id
      where b.paid_kind = 'session_entitlement' and u.id = b.paid_ref),
    (select jsonb_build_object('kind', 'invoice', 'invoice_id', i.id, 'number', i.number,
                               'credited', i.total_cents + coalesce((select sum(c.total_cents) from public.invoices c
                                 where c.workspace_id = i.workspace_id and c.credit_of_invoice_id = i.id
                                   and c.voided_at is null), 0) <= 0)
       from public.invoices i where b.paid_kind = 'invoice' and i.id = b.paid_ref and i.voided_at is null),
    (select jsonb_build_object('kind', 'purchase') from public.session_place_purchases pp
      where pp.booking_id = b.id and pp.state = 'held' limit 1))
    from public.session_bookings b where b.id = p_booking_id;
$function$
