-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.member_there_in_month(p_member_id uuid, p_day date)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce((
    select public.business_day(m.workspace_id, m.joined_at) < t.next
       and (exists (select 1 from public.member_status_days(m.id) d
                     where d.day >= t.first and d.day < t.next
                       and (d.from_status in ('active', 'paused') or d.to_status in ('active', 'paused')))
            or coalesce((select d.to_status from public.member_status_days(m.id) d
                          where d.day < t.first order by d.day desc, d.at desc, d.seq desc limit 1),
                        (select d.from_status from public.member_status_days(m.id) d
                          where d.day >= t.first order by d.day, d.at, d.seq limit 1),
                        m.status) in ('active', 'paused'))
      from public.members m,
           lateral (select date_trunc('month', p_day)::date as first, (date_trunc('month', p_day) + make_interval(months => 1))::date as next) t
     where m.id = p_member_id), false)
$function$
