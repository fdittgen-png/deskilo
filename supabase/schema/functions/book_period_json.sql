-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.book_period_json(p book_periods)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object('id', p.id, 'period_from', p.period_from, 'period_to', p.period_to,
    'reason', p.reason, 'closed_at', p.closed_at, 'reopened_at', p.reopened_at,
    'reopen_reason', p.reopen_reason,
    'closed_by', coalesce((select pr.display_name from public.members m join public.profiles pr on pr.id = m.user_id
                            where m.id = p.closed_by_member_id and not public.member_profile_closed(m.id)), ''));
$function$
