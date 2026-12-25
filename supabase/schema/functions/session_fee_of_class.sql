-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_fee_of_class(p_session_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with parts as (
    select case when c.fee_minor is not null then c.fee_minor when r.settle is null then r.fee_minor end as fee_minor,
           coalesce(c.currency, r.currency) as currency
      from public.session_given_by(p_session_id) g
      -- what was confirmed for it, its confirmed corrections with it: a rule changed later changes nothing
      left join lateral (
        select l.fee_minor + coalesce((select sum(x.fee_minor) from public.session_fee_lines x join public.session_fee_statements y on y.id = x.statement_id
                                        where x.corrects_line_id = l.id and y.state = 'confirmed'), 0)::bigint as fee_minor, t.currency
          from public.session_fee_lines l join public.session_fee_statements t on t.id = l.statement_id
         where l.kind = 'session' and l.session_id = p_session_id and l.practitioner_id = g.practitioner_id and t.state = 'confirmed') c on true
      -- else what is reckoned now, in the currency a statement proposed today is written in
      left join lateral (
        select k.fee_minor, k.settle, w.currency_code as currency
          from public.sessions s join public.workspaces w on w.id = s.workspace_id
          cross join lateral public.session_fee_reckoning(s.id, g.practitioner_id, g.engagement_id, w.currency_code) k
         where c.currency is null and s.id = p_session_id
           -- a session the timetable replaced was never called off: the one that took its place is there
           and not (s.state = 'cancelled' and s.state_reason is not distinct from 'entry_changed')
           and cardinality(public.session_fee_suppliers(s.id, g.practitioner_id, g.engagement_id)) > 0) r on true
     where c.currency is not null or r.currency is not null
  )
  select case when count(*) > 0 and bool_and(p.fee_minor is not null) and count(distinct p.currency) = 1
              then jsonb_build_object('amount_minor', sum(p.fee_minor)::bigint, 'currency', min(p.currency)) end
    from parts p;
$function$
