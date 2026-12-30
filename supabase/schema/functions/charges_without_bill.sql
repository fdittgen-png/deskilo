-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.charges_without_bill(p_workspace_id uuid)
 RETURNS TABLE(charge_id uuid, member_id uuid, day date, what text, amount_cents integer, period text, to_period text, state text)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with charges as (
    select le.*, m.status as member_status, coalesce(le.occurred_on, public.book_local_day(le.workspace_id, le.created_at)) as day_of,
           b.id as bill_id, b.issued_at, b.lines
      from public.ledger_entries le
      join public.members m on m.id = le.member_id
      -- one bill with the use of a month at a time: the one that stands
      left join lateral (select i.id, i.issued_at, i.lines from public.invoices i
                          where i.member_id = le.member_id and i.period = le.period and i.kind in ('usage', 'full') and i.voided_at is null
                          order by i.issued_at desc, i.id limit 1) b on true
     where le.workspace_id = p_workspace_id and le.kind = 'charge' and le.category in ('service', 'package', 'adjustment')
       and le.amount_cents > 0
       and not exists (select 1 from public.ledger_charge_moves cm where cm.charge_id = le.id)
       and not exists (select 1 from public.ledger_credit_moves mv where mv.reversal_ledger_id = le.id)
       -- a rental that was cancelled, that has its own bill, or that gets one of its own
       and not exists (select 1 from public.reservation_charges rc
                        where rc.ledger_charge_id = le.id
                          and (rc.reversed_at is not null or rc.invoice_id is not null or public.reservation_charge_by_itself(rc)))
  ), judged as (
    select c.*, case when c.bill_id is null then 'none' when c.issued_at < c.created_at then 'after' else 'before' end as booked,
           row_number() over (partition by c.member_id, c.period, c.category, c.description, c.issued_at < c.created_at order by c.created_at, c.id) as nth
      from charges c
  ), loose as (
    select j.*, public.member_open_charge_period(j.member_id,
                  greatest(j.period, to_char(public.workspace_today(p_workspace_id), 'YYYY-MM'))) as next_period
      from judged j
     where j.booked = 'after'
        or j.booked = 'before' and j.nth > (select count(*) from jsonb_array_elements(j.lines) l
                                             where l ->> 'kind' = j.category and l ->> 'label' = j.description)
        or j.booked = 'none' and j.member_status = 'exited' and not public.member_billable_in(j.member_id, j.period, 'usage')
  )
  select l.id, l.member_id, l.day_of, l.description, l.amount_cents, l.period, l.next_period,
         -- somebody without a later bill keeps the month asked for, and that one may have its bill already
         case when not public.member_billable_in(l.member_id, l.next_period, 'usage')
                or exists (select 1 from public.invoices i where i.member_id = l.member_id and i.period = l.next_period
                              and i.kind in ('usage', 'full') and i.voided_at is null) then 'left'
              when public.book_period_closed(p_workspace_id, l.day_of) then 'closed'
              when l.booked = 'after' then 'ready' else 'check' end
    from loose l
$function$
