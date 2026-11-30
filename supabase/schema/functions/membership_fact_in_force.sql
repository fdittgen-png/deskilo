-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.membership_fact_in_force(p_user uuid, p_ref text, p_statuses text[])
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (
    select 1 from public.membership_facts f
      join public.enrolled_installations e
        on e.installation_id = f.source_installation_id and e.enabled
       and e.enrolled_at = f.enrolment_epoch
     where f.user_id = p_user and f.network_id = p_ref and f.status = any (p_statuses)
       and f.valid_until + make_interval(secs =>
             (public.setting_value(null, 'identity.clock_skew_seconds') #>> '{}')::int) > now());
$function$
