-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.till_terminal_cashier_asked(p_terminal_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select exists (select 1 from public.till_terminal_leases l
                  where l.terminal_id = p_terminal_id and l.granted_at is null and l.revoked_at is null
                    and l.request_expires_at > now())
$function$
