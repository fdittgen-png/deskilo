-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.rental_charges_invoiced_v1(p_workspace_id uuid, p_reservation_id uuid DEFAULT NULL::uuid, p_reservation_ids uuid[] DEFAULT NULL::uuid[])
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_billing boolean := auth.uid() is not null and public.has_permission(p_workspace_id, 'manageBilling');
  v_desk boolean := auth.uid() is not null and public.has_permission(p_workspace_id, 'manageReservations');
begin
  -- named bookings are answered to whoever may cancel them: their own, and every one of the business for its desk
  if auth.uid() is null or (not v_billing and p_reservation_ids is null) then
    raise exception 'only someone who manages billing reads what is on an invoice' using errcode = 'DKN01';
  end if;
  return jsonb_build_object('charges', coalesce((
    select jsonb_agg(jsonb_build_object(
             'charge_id', c.id, 'reservation_id', c.reservation_id, 'member_id', c.member_id,
             'place', public.reservation_charge_place_day(c) ->> 'place',
             'starts_at', r.starts_at, 'ends_at', r.ends_at, 'amount_cents', case when v_billing or m.user_id = auth.uid() then c.amount_cents end,
             'cancelled', not public.reservation_charge_counts(c),
             'invoice_id', i.id, 'invoice_number', i.number, 'line_id', l.line #>> '{commercial,line_id}',
             'credited', (l.line #>> '{commercial,amounts,gross_minor}')::bigint + coalesce((
                select sum((cl #>> '{commercial,amounts,gross_minor}')::bigint)
                  from public.invoices ci, jsonb_array_elements(ci.lines) cl
                 where ci.workspace_id = p_workspace_id and ci.credit_of_invoice_id = i.id and ci.voided_at is null
                   and cl #>> '{commercial,credits_line_id}' = l.line #>> '{commercial,line_id}'), 0) <= 0)
             order by r.starts_at nulls first, c.id)
      from public.reservation_charges c
      join public.invoices i on i.id = c.invoice_id
      cross join lateral (select x as line from jsonb_array_elements(i.lines) x
                           where x #>> '{commercial,reservation_charge_id}' = c.id::text limit 1) l
      left join public.reservations r on r.id = c.reservation_id
      left join public.members m on m.id = c.member_id
     where c.workspace_id = p_workspace_id and (p_reservation_id is null or c.reservation_id = p_reservation_id)
       and (p_reservation_ids is null or c.reservation_id = any(p_reservation_ids))
       and (v_billing or m.user_id = auth.uid()
            or (v_desk and public.reservation_place_visible(r.workspace_id, r.member_id, r.seat_id, r.desk_id, r.office_id,
                                                            r.level_id, r.removed_place_hidden)))), '[]'::jsonb));
end
$function$
