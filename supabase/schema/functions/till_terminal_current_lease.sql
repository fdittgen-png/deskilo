-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.till_terminal_current_lease(p_terminal_id uuid)
 RETURNS till_terminal_leases
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select l.* from public.till_terminal_leases l
   where l.terminal_id = p_terminal_id and l.granted_at is not null and l.revoked_at is null and l.expires_at > now()
   order by l.granted_at desc limit 1
$function$
