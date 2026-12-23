-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.rental_charge_line(p_line jsonb, p_charge reservation_charges)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_ws public.workspaces;
  v_place text := left(public.reservation_charge_place_day(p_charge) ->> 'place', 200);
  v_digits integer;
  v_from timestamp;
  v_until timestamp;
begin
  select * into v_ws from public.workspaces where id = p_charge.workspace_id;
  v_digits := coalesce(public.currency_minor_digits(v_ws.currency_code), 2);
  select r.starts_at at time zone v_ws.timezone, r.ends_at at time zone v_ws.timezone into v_from, v_until
    from public.reservations r where r.id = p_charge.reservation_id;
  return jsonb_strip_nulls(jsonb_build_object('line_id', p_line -> 'line_id')) || jsonb_build_object(
    'reservation_charge_id', p_charge.id,
    'description', concat_ws(', ', nullif(v_place, ''), to_char(v_from, 'YYYY-MM-DD'),
      to_char(v_from, 'HH24:MI') || '–' || case when v_until::date = v_from::date then '' else to_char(v_until, 'YYYY-MM-DD ') end
        || to_char(v_until, 'HH24:MI')),
    'quantity', p_charge.units::text,
    'unit', case when p_charge.unit = 'half_day' then '{"code": "half_day", "label": "half day", "un_ece_code": ""}'::jsonb
                 else public.session_room_hire_line_unit(p_charge.unit) end,
    'unit_price', round(p_charge.unit_fee_cents / 10::numeric ^ v_digits, v_digits)::text,
    'base_quantity', '1',
    -- a rental is charged with its VAT inside
    'basis', 'gross', 'supply', 'property', 'vat_percent', trim_scale(p_charge.vat_percent),
    'text', jsonb_build_object('kind', 'rental', 'version', 1, 'values', jsonb_build_object(
      'place', coalesce(v_place, ''), 'from', to_char(v_from, 'YYYY-MM-DD"T"HH24:MI'), 'until', to_char(v_until, 'YYYY-MM-DD"T"HH24:MI'))));
end
$function$
