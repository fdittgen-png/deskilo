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
            or (s.state in ('scheduled', 'held_for_payment') and s.ends_at < now()))
       and ((d.day >= p_statement.period_start and d.day < p_statement.period_end)
            or exists (select 1 from confirmed c where d.day >= c.period_start and d.day < c.period_end))
  ), paid as (
    select v.*, e.kind as engagement_kind, l.supplier_id as owed_to,
           round(extract(epoch from v.ends_at - v.starts_at) / 60)::int as length_minutes
      from given v
      left join public.session_practitioner_engagements e on e.workspace_id = v.workspace_id and e.id = v.under
      left join public.session_practitioner_engagement_suppliers l on l.engagement_id = e.id
     where not exists (select 1 from public.session_fee_lines x join public.session_fee_statements t on t.id = x.statement_id
                        where x.kind = 'session' and x.session_id = v.id and x.practitioner_id = v.teacher
                          and t.id <> p_statement.id and (t.state = 'confirmed' or not v.own_period))
       and not (p_statement.state = 'confirmed' and exists (select 1 from public.session_fee_lines x
                 where x.statement_id = p_statement.id and x.kind = 'session' and x.session_id = v.id and x.practitioner_id = v.teacher))
  )
  select p.id, p.teacher, p.under, p.service_id, p.day, p.starts_at, p.length_minutes,
         case when p.state = 'cancelled' then 'called_off' else 'held' end,
         b.booked, b.attended, b.no_shows, b.late_cancelled,
         r.id, r.basis, r.amount_minor,
         -- a session that did not take place earns nothing; an hour's rate is rounded once, on the line, half a unit up
         case when p.state = 'cancelled' then 0
              when r.basis = 'hour' then round(r.amount_minor::numeric * p.length_minutes / 60)::bigint
              when r.basis = 'share' then public.session_fee_share(v.worth_minor, r.share_points)
              else r.amount_minor end,
         case when p.state = 'cancelled' then null
              when p.owed_to is null then 'no_engagement'
              when p.state <> 'completed' then 'not_closed'
              when r.id is null then 'no_rule'
              -- somebody has still to pay, or the rest is on no invoice: the worth is not known yet
              when v.worth_missing && array['to_pay', 'not_invoiced'] then 'worth_open' end,
         p.revision, r.share_points, v.worth_minor, v.worth_missing
    from paid p
    cross join lateral (
      select count(*) filter (where k.state in ('booked', 'held', 'attended', 'no_show'))::int as booked,
             count(*) filter (where k.state = 'attended')::int as attended,
             count(*) filter (where k.state = 'no_show')::int as no_shows,
             count(*) filter (where k.state = 'cancelled' and k.cancelled_late)::int as late_cancelled
        from public.session_bookings k where k.workspace_id = p.workspace_id and k.session_id = p.id) b
    -- the rule for the service goes before the one for every service
    left join lateral (
      select f.* from public.session_fee_rules f
       where f.workspace_id = p.workspace_id and f.engagement_id = p.under and p.state <> 'cancelled'
         and (f.service_id is null or f.service_id = p.service_id) and f.currency = p_statement.currency
         and daterange(f.valid_from, f.valid_until, '[)') @> p.day
       order by f.service_id nulls last limit 1) r on true
    -- the worth is read once, and for a rule by share alone
    cross join lateral (
      select case when r.basis = 'share' then public.session_fee_worth(p.id, p_statement.currency) end as worth_minor,
             case when r.basis = 'share' then public.session_fee_worth_missing(p.id, p_statement.currency) end as worth_missing
      offset 0) v
   where (p.owed_to = p_statement.supplier_id and p.engagement_kind in ('contractor', 'supplied'))
      -- given under no engagement by somebody this supplier sends: listed until a person says under which
      or (p.state <> 'cancelled' and coalesce(p.engagement_kind, 'unstated') = 'unstated' and exists (
            select 1 from public.session_practitioner_engagements o
              join public.session_practitioner_engagement_suppliers os on os.engagement_id = o.id
             where o.workspace_id = p.workspace_id and o.practitioner_id = p.teacher and os.supplier_id = p_statement.supplier_id));
$function$
