-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_booking_rule_costs(p_booking_id uuid, p_rule text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce((select r.rules ->> p_rule
                     from public.session_bookings b
                     join public.sessions s on s.workspace_id = b.workspace_id and s.id = b.session_id
                     join public.session_rule_versions r
                       on r.workspace_id = b.workspace_id and r.service_id = s.service_id and r.version = b.rule_version
                    where b.id = p_booking_id), 'credit') <> 'nothing';
$function$
