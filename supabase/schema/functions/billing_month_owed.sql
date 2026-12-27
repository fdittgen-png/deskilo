-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.billing_month_owed(p_member_id uuid, p_period text, p_kind text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select public.member_billable_in(p_member_id, p_period, p_kind)
      or coalesce((select public.member_there_in_month(m.id, t.first)
                          and (p_kind = 'usage' or not public.member_paused_on(m.id, t.first, m.status))
                     from public.members m, lateral (select to_date(p_period || '-01', 'YYYY-MM-DD') as first) t
                    where m.id = p_member_id), false)
$function$
