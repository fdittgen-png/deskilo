-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.member_gone_in_month(p_member_id uuid, p_day date)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (select 1 from public.member_status_days(p_member_id) d
                  where d.to_status = 'exited' and d.from_status in ('active', 'paused')
                    and d.day < date_trunc('month', p_day)::date)
     and not public.member_there_in_month(p_member_id, p_day)
$function$
