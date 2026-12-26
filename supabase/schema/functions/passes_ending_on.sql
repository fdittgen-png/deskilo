-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.passes_ending_on(p_workspace_id uuid, p_today date)
 RETURNS TABLE(entitlement_id uuid, member_id uuid, pass text, sessions_left integer, valid_until date)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select e.id, e.member_id, coalesce(e.product ->> 'name', ''), e.sessions_left, e.valid_until
    from public.session_entitlements e
    join public.members m on m.workspace_id = e.workspace_id and m.id = e.member_id
   cross join lateral (select public.overview_class_limits() as l) k
   where e.workspace_id = p_workspace_id and public.session_bookable(p_workspace_id, m.id)
     -- a pass alone: a single class or a trial is short by its nature, and a membership has no classes to use up
     and e.product ->> 'kind' = 'session_pass' and e.legacy is null and e.state = 'active'
     and e.valid_from <= p_today and (e.valid_until is null or e.valid_until >= p_today)
     and coalesce(e.sessions_left, 0) > 0
     and not exists (select 1 from public.session_entitlement_freezes f
                      where f.entitlement_id = e.id and p_today between f.from_date and f.to_date)
     -- the hours of a pass by the hour are not classes: such a pass is judged by its days
     and ((e.unit = 'session' and e.sessions_left <= (k.l ->> 'pass_sessions')::int)
          or e.valid_until <= p_today + (k.l ->> 'pass_days')::int)
$function$
