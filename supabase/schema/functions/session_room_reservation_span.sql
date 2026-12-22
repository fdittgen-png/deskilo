-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_room_reservation_span(p_purpose text, p_starts_at timestamp with time zone, p_ends_at timestamp with time zone, p_buffer_before integer, p_buffer_after integer)
 RETURNS tstzrange
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if p_starts_at is null or p_ends_at is null or p_starts_at >= p_ends_at
     or not isfinite(p_starts_at) or not isfinite(p_ends_at)
     or p_ends_at - p_starts_at > (case when p_purpose = 'not_bookable' then make_interval(days => 31) else make_interval(hours => 24) end) then
    perform public.refuse('DKO17', '{"reason": "times"}'::jsonb, 'a reservation ends after it starts, within a day');
  end if;
  if p_buffer_before is null or p_buffer_after is null or p_buffer_before not between 0 and 240
     or p_buffer_after not between 0 and 240 then
    perform public.refuse('DKO17', '{"reason": "shape"}'::jsonb, 'a buffer lasts at most 240 minutes');
  end if;
  return tstzrange(p_starts_at - make_interval(mins => p_buffer_before), p_ends_at + make_interval(mins => p_buffer_after), '[)');
end;
$function$
