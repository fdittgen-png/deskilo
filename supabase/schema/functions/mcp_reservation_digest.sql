-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_reservation_digest(p_reservation_id uuid)
 RETURNS text
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  select md5(concat_ws('|', r.status, r.starts_at, r.ends_at,
                       r.checked_in_at, r.checked_out_at))
    from public.reservations r where r.id = p_reservation_id;
$function$
