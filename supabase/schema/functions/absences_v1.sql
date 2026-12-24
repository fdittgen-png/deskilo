-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.absences_v1(p_workspace_id uuid, p_from date, p_to date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid := public.absence_caller(p_workspace_id);
begin
  return (
    select coalesce(jsonb_agg(jsonb_build_object('absence_id', r.id, 'member_id', r.member_id, 'practitioner_id', p.id,
             'person', coalesce(p.display_name, nullif(public.account_display_name(m.user_id), ''), m.managed_name, ''),
             'starts_at', r.starts_at, 'ends_at', r.ends_at, 'mine', r.member_id = v_me)
             || case r.reader when 'whole' then jsonb_build_object('state', r.state, 'first_day', r.first_day,
                  'last_day', r.last_day, 'review_on', r.review_on, 'event_id', r.event_id,
                  'asked_until', case when e.status = 'pending' and r.state = 'approved' then e.payload -> 'last_day' end,
                  'unanswered', r.state = 'declined' and e.status = 'expired')
                else '{"state": "away"}'::jsonb end order by r.starts_at, r.id), '[]'::jsonb)
      from (select a.*, public.absence_reader(a, v_me) as reader from public.member_absences a
             where a.workspace_id = p_workspace_id and a.first_day <= p_to and coalesce(a.last_day, 'infinity'::date) >= p_from) r
      join public.members m on m.id = r.member_id
      left join public.session_practitioners p on p.workspace_id = r.workspace_id and p.member_id = r.member_id
      left join public.events e on e.id = r.event_id
     where r.reader is not null);
end;
$function$
