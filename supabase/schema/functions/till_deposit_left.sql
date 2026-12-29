-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.till_deposit_left(p_session_id uuid)
 RETURNS bigint
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(s.banked_minor, 0) - coalesce((select sum(m.amount_cents) from public.till_deposit_matches m where m.session_id = s.id), 0)::bigint
    from public.counter_till_sessions s where s.id = p_session_id;
$function$
