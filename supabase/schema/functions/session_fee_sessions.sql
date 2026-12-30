-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_fee_sessions(p_statement session_fee_statements)
 RETURNS TABLE(session_id uuid, practitioner_id uuid, engagement_id uuid, service_id uuid, day date, starts_at timestamp with time zone, minutes integer, outcome text, booked integer, attended integer, no_shows integer, late_cancelled integer, rule_id uuid, basis text, rate_minor bigint, fee_minor bigint, settle text, revision integer, share_points integer, worth_minor bigint, worth_missing text[])
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with confirmed as (
    select t.period_start, t.period_end from public.session_fee_statements t
     where t.workspace_id = p_statement.workspace_id and t.supplier_id = p_statement.supplier_id and t.state = 'confirmed'
       and t.period_start < p_statement.period_start
  ), given as (
    -- the day a session starts on where the business is: it decides the period and the rule
    select s.*, g.practitioner_id as teacher, g.engagement_id as under, d.day,
           (d.day >= p_statement.period_start and d.day < p_statement.period_end) as own_period
      from public.sessions s
      join public.workspaces w on w.id = s.workspace_id
      cross join lateral (select (s.starts_at at time zone coalesce(nullif(w.timezone, ''), 'UTC'))::date as day) d
      cross join lateral public.session_given_by(s.id) g
     where s.workspace_id = p_statement.workspace_id
       and s.starts_at < p_statement.period_end + 2
       and s.starts_at >= least(p_statement.period_start, (select min(c.period_start) from confirmed c)) - 2
       -- a session the timetable replaced was never called off: the one that took its place is there
       and (s.state = 'completed' or (s.state = 'cancelled' and s.state_reason is distinct from 'entry_changed')
            or (s.state in ('scheduled', 'held_for_payment') and s.ends_at < public.business_now(p_statement.workspace_id)))
       and ((d.day >= p_statement.period_start and d.day < p_statement.period_end)
            or exists (select 1 from confirmed c where d.day >= c.period_start and d.day < c.period_end))
  ), paid as (
    select v.* from given v
     where not exists (select 1 from public.session_fee_lines x join public.session_fee_statements t on t.id = x.statement_id
                        where x.kind = 'session' and x.session_id = v.id and x.practitioner_id = v.teacher
                          and t.id <> p_statement.id and (t.state = 'confirmed' or not v.own_period))
       and not (p_statement.state = 'confirmed' and exists (select 1 from public.session_fee_lines x
                 where x.statement_id = p_statement.id and x.kind = 'session' and x.session_id = v.id and x.practitioner_id = v.teacher))
  )
  select p.id, p.teacher, p.under, p.service_id, p.day, p.starts_at, r.minutes,
         case when p.state = 'cancelled' then 'called_off' else 'held' end,
         b.booked, b.attended, b.no_shows, b.late_cancelled,
         r.rule_id, r.basis, r.rate_minor, r.fee_minor, r.settle, p.revision, r.share_points, r.worth_minor, r.worth_missing
    from paid p
    cross join lateral (
      select count(*) filter (where k.state in ('booked', 'held', 'attended', 'no_show'))::int as booked,
             count(*) filter (where k.state = 'attended')::int as attended,
             count(*) filter (where k.state = 'no_show')::int as no_shows,
             count(*) filter (where k.state = 'cancelled' and k.cancelled_late)::int as late_cancelled
        from public.session_bookings k where k.workspace_id = p.workspace_id and k.session_id = p.id) b
    cross join lateral public.session_fee_reckoning(p.id, p.teacher, p.under, p_statement.currency) r
   where p_statement.supplier_id = any (public.session_fee_suppliers(p.id, p.teacher, p.under));
$function$
