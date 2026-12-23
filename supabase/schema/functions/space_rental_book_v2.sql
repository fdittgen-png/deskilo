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
  v_end timestamptz;
  v_charge public.reservation_charges;
begin
  perform public.space_rental_gate(p_workspace_id, p_unit);
  v_end := public.space_rental_end(p_workspace_id, p_kind, p_starts_at, p_unit, p_units, p_ends_at);
  v_done := public.command_request_begin(p_workspace_id, p_request_id, 'space_rental_book',
    md5(jsonb_build_array(p_customer_id, p_kind, p_place_id, p_starts_at, p_unit, p_units, v_end)::text));
  if v_done is not null then return v_done; end if;
  perform public.space_rental_customer_check(p_workspace_id, p_customer_id);
  perform public.space_rental_place_check(p_workspace_id, p_kind, p_place_id);
  v_charge := public.space_rental_put(p_workspace_id, p_customer_id, p_kind, p_place_id, p_starts_at, v_end, p_unit);
  return public.command_request_end(p_workspace_id, p_request_id,
    jsonb_build_object('reservation_id', v_charge.reservation_id, 'ends_at', v_end, 'amount_cents', v_charge.amount_cents,
                       'unit', v_charge.unit, 'units', v_charge.units, 'price_line_id', v_charge.price_line_id));
end $function$
