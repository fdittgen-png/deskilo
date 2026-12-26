-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.rental_charges_open_v1(p_workspace_id uuid, p_member_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if auth.uid() is null or not public.has_permission(p_workspace_id, 'manageBilling') then
    raise exception 'only someone who manages billing reads what is to be invoiced' using errcode = 'DKN01';
  end if;
  return jsonb_build_object('charges', coalesce((
    select jsonb_agg(jsonb_build_object(
             'charge_id', c.id, 'reservation_id', c.reservation_id, 'member_id', c.member_id,
             'customer', coalesce(nullif(public.billing_party_display_name(c.member_id), ''),
                                  (select public.session_person_name(m) from public.members m where m.id = c.member_id)),
             'place', public.reservation_charge_place_day(c) ->> 'place',
             'starts_at', r.starts_at, 'ends_at', r.ends_at,
             'unit', c.unit, 'units', c.units, 'unit_fee_cents', c.unit_fee_cents, 'amount_cents', c.amount_cents,
             'vat_percent', trim_scale(c.vat_percent), 'currency', w.currency_code)
             order by r.starts_at, c.id)
      from public.reservation_charges c
      join public.reservations r on r.id = c.reservation_id and r.status in ('reserved', 'checked_in', 'completed')
      join public.workspaces w on w.id = c.workspace_id
     where c.workspace_id = p_workspace_id and (p_member_id is null or c.member_id = p_member_id)
       and c.reversed_at is null and c.invoice_id is null and public.reservation_charge_by_itself(c)
       and public.reservation_charge_month_invoice(c) is null), '[]'::jsonb));
end
$function$
