-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.space_rental_series_preview_v1(p_workspace_id uuid, p_kind text, p_place_id uuid, p_starts_at timestamp with time zone, p_unit text, p_units integer, p_ends_at timestamp with time zone, p_pattern text, p_until date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_vat boolean;
  v_dates jsonb;
begin
  perform public.space_rental_gate(p_workspace_id, p_unit);
  perform public.space_rental_place_check(p_workspace_id, p_kind, p_place_id);
  v_vat := public.workspace_charges_vat(p_workspace_id);
  select jsonb_agg(jsonb_build_object('day', w.on_day, 'starts_at', w.starts_at, 'ends_at', w.ends_at, 'taken', t.taken,
           'amount_minor', case when not t.taken then
             (public.price_rule_quote(p_workspace_id, p_kind, p_place_id, w.starts_at, w.ends_at, p_unit) ->> 'amount_minor')::bigint end,
           'vat_percent', case when v_vat then coalesce(public.workspace_default_vat_percent(p_workspace_id, w.on_day), 0)
                               else 0 end) order by w.starts_at)
    into v_dates
    from public.space_rental_series_windows(p_workspace_id, p_kind, p_starts_at, p_unit, p_units, p_ends_at, p_pattern,
                                            p_until) w
    cross join lateral (select public.space_rental_place_held(p_workspace_id, p_kind, p_place_id,
                                                              tstzrange(w.starts_at, w.ends_at)) as taken) t;
  return jsonb_build_object('dates', v_dates);
end $function$
