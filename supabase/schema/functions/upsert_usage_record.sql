-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.upsert_usage_record(p_reservation_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_res public.reservations;
  v_rules jsonb;
  v_tz text;
  v_actual int;
  v_reserved int;
  v_id uuid;
begin
  select * into v_res from public.reservations where id = p_reservation_id;
  if v_res.id is null then return null; end if;
  select booking_rules, timezone into v_rules, v_tz
    from public.workspaces where id = v_res.workspace_id;
  v_tz := coalesce(v_tz, 'UTC');
  -- The same predicate the statement and the quota use (0118): a booking
  -- that does not count for usage leaves no record either, or the two
  -- would disagree about the same month.
  if not public.reservation_counts_for_usage(
           v_res, coalesce(v_rules, '{}'::jsonb), v_tz) then
    return null;
  end if;
  if v_res.status not in ('reserved', 'checked_in', 'completed') then
    return null;
  end if;

  v_reserved := greatest(0, (extract(epoch from
    (v_res.ends_at - v_res.starts_at)) / 60)::int);
  v_actual := case
    when v_res.checked_in_at is null then null
    else greatest(0, (extract(epoch from
      (coalesce(v_res.checked_out_at, v_res.ends_at)
       - v_res.checked_in_at)) / 60)::int)
  end;

  insert into public.usage_records
    (workspace_id, member_id, reservation_id, period,
     reserved_from, reserved_to, checked_in_at, checked_out_at,
     counted_minutes, reserved_minutes, actual_minutes, space_label)
  values
    (v_res.workspace_id, v_res.member_id, v_res.id,
     to_char(v_res.starts_at at time zone v_tz, 'YYYY-MM'),
     v_res.starts_at, v_res.ends_at, v_res.checked_in_at,
     v_res.checked_out_at, v_reserved, v_reserved, v_actual,
     coalesce(v_res.space_label, ''))
  on conflict (reservation_id) do update
    set checked_in_at = excluded.checked_in_at,
        checked_out_at = excluded.checked_out_at,
        actual_minutes = excluded.actual_minutes,
        space_label = excluded.space_label,
        -- A corrected record keeps its counted time; an uncorrected one
        -- tracks the reservation, which a validated correction moves.
        counted_minutes = case
          when public.usage_records.basis = 'corrected'
            then public.usage_records.counted_minutes
          else excluded.reserved_minutes end,
        reserved_minutes = case
          when public.usage_records.basis = 'corrected'
            then public.usage_records.reserved_minutes
          else excluded.reserved_minutes end
  returning id into v_id;
  return v_id;
end;
$function$
