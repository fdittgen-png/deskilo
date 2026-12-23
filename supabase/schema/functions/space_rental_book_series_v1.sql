-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.space_rental_book_series_v1(p_workspace_id uuid, p_request_id uuid, p_customer_id uuid, p_kind text, p_place_id uuid, p_starts_at timestamp with time zone, p_unit text, p_units integer, p_ends_at timestamp with time zone, p_pattern text, p_until date)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_done jsonb;
  v_dates jsonb;
  v_date record;
  v_charge public.reservation_charges;
  v_booked jsonb := '[]'::jsonb;
  v_taken jsonb := '[]'::jsonb;
  v_total bigint := 0;
  v_state text;
  v_words text;
  v_detail text;
  v_hint text;
begin
  perform public.space_rental_gate(p_workspace_id, p_unit);
  select jsonb_agg(to_jsonb(w) order by w.starts_at) into v_dates
    from public.space_rental_series_windows(p_workspace_id, p_kind, p_starts_at, p_unit, p_units, p_ends_at, p_pattern,
                                            p_until) w;
  v_done := public.command_request_begin(p_workspace_id, p_request_id, 'space_rental_book',
    md5(jsonb_build_array('series', p_customer_id, p_kind, p_place_id, p_starts_at, p_unit, p_units, p_ends_at, p_pattern,
                          p_until)::text));
  if v_done is not null then return v_done; end if;
  perform public.space_rental_customer_check(p_workspace_id, p_customer_id);
  perform public.space_rental_place_check(p_workspace_id, p_kind, p_place_id);
  for v_date in select w.* from jsonb_to_recordset(v_dates) as w(on_day date, starts_at timestamptz, ends_at timestamptz)
                 order by w.starts_at loop
    begin
      v_charge := public.space_rental_put(p_workspace_id, p_customer_id, p_kind, p_place_id, v_date.starts_at,
                                          v_date.ends_at, p_unit);
      v_booked := v_booked || jsonb_build_object('reservation_id', v_charge.reservation_id, 'day', v_date.on_day,
        'starts_at', v_date.starts_at, 'ends_at', v_date.ends_at, 'amount_cents', v_charge.amount_cents);
      v_total := v_total + v_charge.amount_cents;
    exception
      -- a booking holds the place then, or a class or a practitioner's reservation does (reservation_shared_room_guard)
      when exclusion_violation or sqlstate 'DKK37' then
        v_taken := v_taken || to_jsonb(v_date.on_day);
      when others then
        -- the refusal keeps its code and its words, and says which date it is about
        get stacked diagnostics v_state = returned_sqlstate, v_words = message_text, v_detail = pg_exception_detail,
                                v_hint = pg_exception_hint;
        raise exception '%', v_words using errcode = v_state, hint = coalesce(v_hint, ''),
          detail = (case when v_detail like '{%' then v_detail::jsonb
                         else jsonb_strip_nulls(jsonb_build_object('reason', nullif(v_detail, ''))) end
                    || jsonb_build_object('series_date', v_date.on_day))::text;
    end;
  end loop;
  if v_booked = '[]'::jsonb then
    raise exception 'the place is taken on every date of the series' using errcode = '23P01',
      detail = jsonb_build_object('reason', 'series_all_taken')::text;
  end if;
  return public.command_request_end(p_workspace_id, p_request_id,
    jsonb_build_object('reservations', v_booked, 'taken', v_taken, 'amount_cents', v_total));
end $function$
