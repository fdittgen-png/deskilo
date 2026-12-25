-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_fee_reckoning(p_session_id uuid, p_practitioner_id uuid, p_engagement_id uuid, p_currency text)
 RETURNS TABLE(minutes integer, rule_id uuid, basis text, rate_minor bigint, fee_minor bigint, settle text, share_points integer, worth_minor bigint, worth_missing text[])
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select p.minutes, r.id, r.basis, r.amount_minor,
         -- a session that did not take place earns nothing; an hour's rate is rounded once, on the line, half a unit up
         case when p.state = 'cancelled' then 0
              when r.basis = 'hour' then round(r.amount_minor::numeric * p.minutes / 60)::bigint
              when r.basis = 'share' then public.session_fee_share(v.worth_minor, r.share_points)
              else r.amount_minor end,
         case when p.state = 'cancelled' then null
              when not exists (select 1 from public.session_practitioner_engagement_suppliers l where l.engagement_id = p_engagement_id) then 'no_engagement'
              when p.state <> 'completed' then 'not_closed'
              when r.id is null then 'no_rule'
              -- somebody has still to pay, or the rest is on no invoice: the worth is not known yet
              when v.worth_missing && array['to_pay', 'not_invoiced'] then 'worth_open' end,
         r.share_points, v.worth_minor, v.worth_missing
    from (select s.id, s.workspace_id, s.service_id, s.state, round(extract(epoch from s.ends_at - s.starts_at) / 60)::int as minutes,
                 -- the day it starts on where the business is decides the rule
                 (s.starts_at at time zone coalesce(nullif(w.timezone, ''), 'UTC'))::date as day
            from public.sessions s join public.workspaces w on w.id = s.workspace_id where s.id = p_session_id) p
    -- the rule for the service goes before the one for every service
    left join lateral (
      select f.* from public.session_fee_rules f
       where f.workspace_id = p.workspace_id and f.engagement_id = p_engagement_id and p.state <> 'cancelled'
         and (f.service_id is null or f.service_id = p.service_id) and f.currency = p_currency
         and daterange(f.valid_from, f.valid_until, '[)') @> p.day
       order by f.service_id nulls last limit 1) r on true
    -- the worth is read once, and for a rule by share alone
    cross join lateral (
      select case when r.basis = 'share' then public.session_fee_worth(p.id, p_currency) end as worth_minor,
             case when r.basis = 'share' then public.session_fee_worth_missing(p.id, p_currency) end as worth_missing
      offset 0) v;
$function$
