-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.till_card_days(p_workspace_id uuid)
 RETURNS TABLE(till_id uuid, till text, site_id uuid, day date, cents bigint)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with zone as materialized (
    select coalesce(nullif(w.timezone, ''), 'UTC') as tz, upper(w.currency_code) as currency, public.workspace_today(w.id) as today
      from public.workspaces w where w.id = p_workspace_id
  ), moves (session_id, happened, cents, back) as (
    select r.till_session_id, r.finalized_at, t.amount_minor, false
      from zone z cross join public.counter_tenders t
      join public.counter_receipts r on r.workspace_id = t.workspace_id and r.id = t.receipt_id
     where t.workspace_id = p_workspace_id and t.kind = 'card' and t.state = 'accepted' and r.state = 'finalized'
       and r.kind in ('sale', 'payment') and r.corrects_receipt_id is null and upper(r.currency) = z.currency
    union all
    -- an invoice paid by card at the till and paid back there
    select b.till_session_id, b.finalized_at, -t.amount_minor, false
      from zone z cross join public.counter_payment_reversals v
      join public.counter_receipts b on b.workspace_id = v.workspace_id and b.id = v.reversal_receipt_id
      join public.counter_tenders t on t.workspace_id = v.workspace_id and t.receipt_id = v.payment_receipt_id and t.kind = 'card' and t.state = 'accepted'
     where v.workspace_id = p_workspace_id and upper(b.currency) = z.currency
    union all
    -- money given back another way than cash is card money where the sale was paid by card, as the books have it
    select o.till_session_id, coalesce(f.happened_at, f.created_datetime), -f.amount_minor, true
      from zone z cross join public.counter_refunds f
      join public.counter_receipts k on k.workspace_id = f.workspace_id and k.id = f.receipt_id
      join public.counter_receipts o on o.workspace_id = k.workspace_id and o.id = k.corrects_receipt_id
     where f.workspace_id = p_workspace_id and f.kind <> 'cash' and upper(k.currency) = z.currency
       and exists (select 1 from public.counter_tenders x
                    where x.workspace_id = p_workspace_id and x.receipt_id = o.id and x.state = 'accepted' and x.kind = 'card')
  ), placed as (
    select s.till_id, c.business_date, m.back, (m.happened at time zone z.tz)::date as own_day, s.id is not null as in_session, sum(m.cents) as cents
      from zone z cross join moves m
      left join public.counter_till_sessions s on s.workspace_id = p_workspace_id and s.id = m.session_id
      left join public.counter_day_closes c on c.workspace_id = p_workspace_id and c.id = s.day_close_id
     group by 1, 2, 3, 4, 5
  ), closed as (
    select p.till_id, case when p.back then p.own_day else coalesce(p.business_date, p.own_day) end as day, p.own_day, p.cents
      from zone z cross join placed p
     where case when p.in_session and not p.back then p.business_date is not null
                -- what is given back waits for the closing of that day where the till is still open
                else not exists (select 1 from public.counter_till_sessions x
                                  where x.workspace_id = p_workspace_id and x.till_id = p.till_id and x.day_close_id is null
                                    and (x.opened_at at time zone z.tz)::date <= p.own_day)
                     and (p.own_day < z.today or exists (select 1 from public.counter_till_sessions x
                                  join public.counter_day_closes y on y.workspace_id = x.workspace_id and y.id = x.day_close_id
                                 where x.workspace_id = p_workspace_id and x.till_id = p.till_id and y.business_date = p.own_day)) end
  )
  select d.till_id, coalesce(t.name, ''), t.site_id, d.day, sum(d.cents)::bigint
    from closed d left join public.counter_tills t on t.workspace_id = p_workspace_id and t.id = d.till_id
   where not public.till_day_left_out(p_workspace_id, d.own_day)
   group by 1, 2, 3, 4;
$function$
