-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.reservation_request_digest(p_seat_id uuid, p_desk_id uuid, p_office_id uuid, p_level_id uuid, p_starts_at timestamp with time zone, p_ends_at timestamp with time zone, p_check_in boolean)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select md5(concat_ws('|',
    coalesce(p_seat_id::text, ''), coalesce(p_desk_id::text, ''),
    coalesce(p_office_id::text, ''), coalesce(p_level_id::text, ''),
    coalesce(extract(epoch from p_starts_at)::text, ''),
    coalesce(extract(epoch from p_ends_at)::text, ''),
    coalesce(p_check_in, false)::text));
$function$
