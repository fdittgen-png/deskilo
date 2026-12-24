-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.absence_answer(p_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object('absence_id', a.id, 'member_id', a.member_id, 'state', a.state, 'starts_at', a.starts_at,
                            'ends_at', a.ends_at, 'first_day', a.first_day, 'last_day', a.last_day, 'review_on', a.review_on,
                            'event_id', (select e.id from public.events e where e.type = 'member_absence' and e.status = 'pending'
                                            and e.payload ->> 'absence_id' = a.id::text), 'replayed', false)
    from public.member_absences a where a.id = p_id
$function$
