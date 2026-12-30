-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.till_book_receipts(p_workspace_id uuid, p_tz text, p_from date, p_to date)
 RETURNS TABLE(id uuid, kind text, number text, currency text, finalized_at timestamp with time zone, day date, total_minor bigint, sale_id uuid, session_id uuid, till_name text, site_id uuid, close_id uuid, final_at timestamp with time zone, left_out boolean)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with span as (
    select p_from::timestamp at time zone p_tz as since, (p_to + 1)::timestamp at time zone p_tz as until
  ), shut as materialized (
    select bp.period_from, bp.period_to, bp.closed_at, (bp.period_to + 1)::timestamp at time zone p_tz as over from public.book_periods bp
     where bp.workspace_id = p_workspace_id and bp.reopened_at is null and not bp.till_left_out and bp.period_from < p_from
  ), dated as materialized (
    select r.id, r.till_session_id from span, public.counter_receipts r
     where r.workspace_id = p_workspace_id and r.state = 'finalized' and r.finalized_at >= span.since and r.finalized_at < span.until
    union
    -- a period closed before its last days were over: two days cover every change of the clock
    select r.id, r.till_session_id from shut p join public.counter_receipts r
        on r.workspace_id = p_workspace_id and r.state = 'finalized' and r.finalized_at >= p.closed_at - make_interval(days => 2) and r.finalized_at < p.over
  ), ran as materialized (
    -- the days a session can hold entries of
    select s.id, s.day_close_id, least((s.opened_at at time zone p_tz)::date, c.business_date) as first_day,
           greatest((coalesce(c.happened_at, c.created_datetime) at time zone p_tz)::date, c.business_date) as last_day, coalesce(c.happened_at, c.created_datetime) as closed_at
      from public.counter_till_sessions s join public.counter_day_closes c on c.workspace_id = s.workspace_id and c.id = s.day_close_id
     where s.workspace_id = p_workspace_id
  ), closes as materialized (
    select n.day_close_id as id from ran n where n.first_day <= p_to and n.last_day >= p_from
    union select n.day_close_id from ran n join shut p on n.closed_at > p.closed_at and n.first_day <= p.period_to and n.last_day >= p.period_from
    union select n.day_close_id from ran n join dated d on d.till_session_id = n.id
  ), closed as materialized (
    select r.id from closes k join ran n on n.day_close_id = k.id
      join public.counter_receipts r on r.till_session_id = n.id and r.workspace_id = p_workspace_id and r.state = 'finalized'
  ), wanted as (
    select d.id from dated d union select c.id from closed c
    union select k.id from closed c join public.counter_receipts k on k.workspace_id = p_workspace_id and k.corrects_receipt_id = c.id and k.state = 'finalized'
  )
  select r.id, r.kind, r.number, r.currency, r.finalized_at, d.day, r.total_minor, coalesce(o.id, r.id), s.id, t.name, t.site_id, c.id,
         case when f.at is not null then greatest(f.at, r.finalized_at) end,
         f.at is null or public.till_day_left_out(p_workspace_id, d.day)
    from wanted w
    join public.counter_receipts r on r.id = w.id
    left join public.counter_receipts o on o.workspace_id = r.workspace_id and o.id = r.corrects_receipt_id
    left join public.counter_till_sessions s on s.workspace_id = r.workspace_id and s.id = coalesce(r.till_session_id, o.till_session_id)
    left join public.counter_tills t on t.workspace_id = r.workspace_id and t.id = s.till_id
    left join public.counter_day_closes c on c.workspace_id = r.workspace_id and c.id = s.day_close_id
    cross join lateral (select (r.finalized_at at time zone p_tz)::date as day,
                               ((coalesce(o.finalized_at, r.finalized_at) at time zone p_tz)::date + 1)::timestamp at time zone p_tz as over) d
    cross join lateral (select case when s.id is not null then coalesce(c.happened_at, c.created_datetime) when d.over <= public.business_now(p_workspace_id) then d.over end as at) f
   where r.kind in ('sale', 'correction');
$function$
