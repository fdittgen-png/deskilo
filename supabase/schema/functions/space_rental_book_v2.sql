-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.space_rental_book_v2(p_workspace_id uuid, p_request_id uuid, p_customer_id uuid, p_kind text, p_place_id uuid, p_starts_at timestamp with time zone, p_unit text, p_units integer, p_ends_at timestamp with time zone)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_done jsonb;
  v_end timestamptz := p_ends_at;
  v_id uuid;
  v_charge public.reservation_charges;
begin
  if auth.uid() is null or not public.has_permission(p_workspace_id, 'manageBilling') then
    raise exception 'only someone who manages billing rents a place out' using errcode = 'DKN01';
  end if;
  if not public.feature_effective(p_workspace_id, 'spaceRental')
     or not public.feature_effective(p_workspace_id, 'billingCustomers') then
    raise exception 'renting out spaces is not switched on' using errcode = 'DKK40';
  end if;
  if p_unit is not null and not public.price_unit_known(p_unit) then
    raise exception 'a price unit nobody knows' using errcode = 'DKK41', detail = 'price_unit_unknown';
  end if;
  -- a length in a unit sets the end
  if p_unit is not null and p_units is not null then
    v_end := public.price_unit_span_end(p_unit, p_starts_at, p_units, p_workspace_id);
  end if;
  if p_kind not in ('level', 'office', 'desk', 'seat') or p_starts_at is null or v_end is null or v_end <= p_starts_at then
    raise exception 'one place, and an end after the start' using errcode = 'DKK41';
  end if;
  v_done := public.command_request_begin(p_workspace_id, p_request_id, 'space_rental_book',
    md5(jsonb_build_array(p_customer_id, p_kind, p_place_id, p_starts_at, p_unit, p_units, v_end)::text));
  if v_done is not null then return v_done; end if;
  if not exists (select 1 from public.billing_parties b
                  where b.workspace_id = p_workspace_id and b.member_id = p_customer_id and b.archived_at is null) then
    raise exception 'the customer is archived or not a billing customer here' using errcode = 'DKK39',
      detail = 'space_rental_customer_unknown';
  end if;
  if not public.price_rule_place_ours(p_workspace_id, p_kind, p_place_id) then
    raise exception 'the place is not of this business' using errcode = 'DKK41';
  end if;
  insert into public.reservations (workspace_id, member_id, level_id, office_id, desk_id, seat_id, starts_at, ends_at,
                                   status, rented, rental_unit)
  values (p_workspace_id, p_customer_id, case when p_kind = 'level' then p_place_id end,
          case when p_kind = 'office' then p_place_id end, case when p_kind = 'desk' then p_place_id end,
          case when p_kind = 'seat' then p_place_id end, p_starts_at, v_end, 'reserved', true, p_unit)
  returning id into v_id;
  -- the charge trigger priced it by the place's lines; none for this length refuses the rental whole
  select * into v_charge from public.reservation_charges c where c.reservation_id = v_id and c.reversed_at is null;
  if v_charge.id is null then
    raise exception 'the place has no rental price for this length' using errcode = 'DKK38',
      detail = 'space_rental_no_fee';
  end if;
  return public.command_request_end(p_workspace_id, p_request_id,
    jsonb_build_object('reservation_id', v_id, 'ends_at', v_end, 'amount_cents', v_charge.amount_cents,
                       'unit', v_charge.unit, 'units', v_charge.units, 'price_line_id', v_charge.price_line_id));
end;
$function$
