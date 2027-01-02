-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.till_card_days(p_workspace_id uuid, p_from date DEFAULT '-infinity'::date, p_to date DEFAULT 'infinity'::date)
 RETURNS TABLE(till_id uuid, till text, site_id uuid, day date, kind text, cents bigint)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with zone as materialized (
    select coalesce(nullif(w.timezone, ''), 'UTC') as tz, upper(w.currency_code) as currency, public.workspace_today(w.id) as today,
           exists (select 1 from public.book_periods b where b.workspace_id = w.id and b.till_left_out and b.reopened_at is null) as left_out
      from public.workspaces w where w.id = p_workspace_id
  ), sessions as materialized (
    select s.id, s.till_id, s.opened_at, s.day_close_id, c.business_date
      from public.counter_till_sessions s
      left join public.counter_day_closes c on c.workspace_id = s.workspace_id and c.id = s.day_close_id
     where s.workspace_id = p_workspace_id
  ), moves (session_id, own_day, kind, cents, back) as (
    -- the own day of a sale inside a session matters only where a day was left out of the books
    select r.till_session_id,
           case when r.till_session_id is null or (select z.left_out from zone z) then (r.finalized_at at time zone (select z.tz from zone z))::date end,
           t.kind, sum(t.amount_minor), false
      from public.counter_tenders t
      join public.counter_receipts r on r.id = t.receipt_id
     where t.workspace_id = p_workspace_id and r.workspace_id = p_workspace_id and t.kind in ('card', 'meal_voucher') and t.state = 'accepted' and r.state = 'finalized'
       and r.kind in ('sale', 'payment') and r.corrects_receipt_id is null and upper(r.currency) = (select z.currency from zone z)
       -- a session belongs to the day of its closing; a day to either side is enough for every time zone
       and (r.till_session_id in (select s.id from sessions s where s.business_date between p_from and p_to)
            or (r.till_session_id is null and r.finalized_at >= p_from - 1 and r.finalized_at < p_to + 2))
     group by 1, 2, 3
    union all
    -- an invoice paid by card at the till and paid back there
    select b.till_session_id, (b.finalized_at at time zone (select z.tz from zone z))::date, 'card', -t.amount_minor, false
      from public.counter_payment_reversals v
      join public.counter_receipts b on b.workspace_id = v.workspace_id and b.id = v.reversal_receipt_id
      join public.counter_tenders t on t.workspace_id = v.workspace_id and t.receipt_id = v.payment_receipt_id and t.kind = 'card' and t.state = 'accepted'
     where v.workspace_id = p_workspace_id and upper(b.currency) = (select z.currency from zone z)
    union all
    -- what a voucher paid goes back to the voucher; other money than cash is card money where the sale was paid by card, as the books have it
    select o.till_session_id, (coalesce(f.happened_at, f.created_datetime) at time zone (select z.tz from zone z))::date,
           case when f.kind = 'meal_voucher' then 'meal_voucher' else 'card' end, -f.amount_minor, true
      from public.counter_refunds f
      join public.counter_receipts k on k.workspace_id = f.workspace_id and k.id = f.receipt_id
      join public.counter_receipts o on o.workspace_id = k.workspace_id and o.id = k.corrects_receipt_id
     where f.workspace_id = p_workspace_id and f.kind <> 'cash' and upper(k.currency) = (select z.currency from zone z)
       and (f.kind = 'meal_voucher'
            or exists (select 1 from public.counter_tenders x
                        where x.workspace_id = p_workspace_id and x.receipt_id = o.id and x.state = 'accepted' and x.kind = 'card'))
  ), placed as (
    select s.till_id, s.business_date, m.back, m.own_day, s.id is not null as in_session, m.kind, sum(m.cents) as cents
      from moves m left join sessions s on s.id = m.session_id
     group by 1, 2, 3, 4, 5, 6
  ), closed as (
    select p.till_id, case when p.back then p.own_day else coalesce(p.business_date, p.own_day) end as day, p.own_day, p.kind, p.cents
      from zone z cross join placed p
     where case when p.in_session and not p.back then p.business_date is not null
                -- what is given back waits for the closing of that day where the till is still open
                else not exists (select 1 from sessions x
                                  where x.till_id = p.till_id and x.day_close_id is null
                                    and (x.opened_at at time zone z.tz)::date <= p.own_day)
                     and (p.own_day < z.today
                          or exists (select 1 from sessions x where x.till_id = p.till_id and x.business_date = p.own_day)) end
  )
  select d.till_id, coalesce(t.name, ''), t.site_id, d.day, d.kind, sum(d.cents)::bigint
    from closed d left join public.counter_tills t on t.workspace_id = p_workspace_id and t.id = d.till_id
   where d.day between p_from and p_to and not case when (select z.left_out from zone z) then public.till_day_left_out(p_workspace_id, d.own_day) else false end
   group by 1, 2, 3, 4, 5;
$function$
