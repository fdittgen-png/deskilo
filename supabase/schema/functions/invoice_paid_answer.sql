-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_paid_answer(p_invoice_id uuid)
 RETURNS TABLE(collected boolean, whole boolean, given_up boolean, cents bigint, completed_on date)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select s.collector_id is not null,
         case when s.collector_id is not null then s.state = 'paid' and n.credited < i.total_cents
              -- credited after it was paid, it stays paid: what is paid back is a matter of the credit note
              else coalesce(m.status = 'confirmed' and (s.state = 'paid' or m.paid_cents >= i.total_cents), false) end,
         case when s.collector_id is not null then s.state = 'given_up' and n.credited < i.total_cents
              else coalesce(m.status = 'confirmed' and m.writeoff_at is not null, false) end,
         -- a credit note in a collective invoice was taken off what the customer paid there
         case when s.collector_id is not null then case when s.state = 'paid' then greatest(i.total_cents - n.taken_off, 0) else 0 end
              when m.status = 'confirmed' then coalesce(m.paid_cents, 0) else 0 end::bigint,
         case when s.state = 'paid' then (
           select max(coalesce(l.occurred_on, (p.matched_at at time zone coalesce(nullif(w.timezone, ''), 'UTC'))::date))
             from (select x.matched_at, x.payment_ledger_id, x.event_id from public.invoice_match_payments x where x.invoice_id = s.collector_id
                   union all
                   select y.matched_at, y.payment_ledger_id, y.event_id from public.invoice_matches y
                    where y.invoice_id = s.collector_id
                      and not exists (select 1 from public.invoice_match_payments x where x.invoice_id = s.collector_id)) p
             left join public.ledger_entries l on l.id = p.payment_ledger_id
             left join public.events e on e.id = p.event_id
            where e.status is distinct from 'pending') end
    from public.invoices i
    join public.workspaces w on w.id = i.workspace_id
   cross join lateral public.invoice_standing(i.id) s
    left join public.invoice_matches m on m.invoice_id = i.id and s.collector_id is null
   cross join lateral (
     select coalesce(-sum(c.total_cents), 0) as credited,
            coalesce(-sum(c.total_cents) filter (where c.settled_by_invoice_id is not null), 0) as taken_off
       from public.invoices c
      where c.workspace_id = i.workspace_id and c.credit_of_invoice_id = i.id and c.total_cents < 0 and c.voided_at is null) n
   where i.id = p_invoice_id
$function$
