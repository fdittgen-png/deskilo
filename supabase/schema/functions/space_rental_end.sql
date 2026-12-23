-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.space_rental_end(p_workspace_id uuid, p_kind text, p_starts_at timestamp with time zone, p_unit text, p_units integer, p_ends_at timestamp with time zone)
 RETURNS timestamp with time zone
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_end timestamptz := p_ends_at;
begin
  if p_unit is not null and p_units is not null then
    v_end := public.price_unit_span_end(p_unit, p_starts_at, p_units, p_workspace_id);
  end if;
  if p_kind is null or p_kind not in ('level', 'office', 'desk', 'seat') or p_starts_at is null or v_end is null
     or v_end <= p_starts_at then
    raise exception 'one place, and an end after the start' using errcode = 'DKK41';
  end if;
  return v_end;
end $function$
