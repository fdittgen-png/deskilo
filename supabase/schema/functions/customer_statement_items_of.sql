-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.customer_statement_items_of(p_workspace_id uuid, p_member_ids uuid[], p_cutoff timestamp with time zone)
 RETURNS TABLE(member_id uuid, currency text, kind text, item_id uuid, amount_cents bigint, sort_at timestamp with time zone, sort_key text, line jsonb)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
 SET plan_cache_mode TO 'force_generic_plan'
AS $function$
begin
  return query
  with docs as (
    select i.id, i.member_id, i.number, i.currency, i.issued_at, i.total_cents, i.credit_of_invoice_id,
           (i.voided_at is not null and i.voided_at < p_cutoff)
           or exists (select 1 from public.invoices s
                       where s.id = i.settled_by_invoice_id and s.issued_at < p_cutoff) as closed
      from public.invoices i
     where i.workspace_id = p_workspace_id and i.member_id = any (p_member_ids)
       and i.issued_at < p_cutoff and i.total_cents <> 0
  ),
  -- The parts allocated by the cutoff, what of each was kept as a credit on the account by then, and whether it
  -- awaits approval.
  parts as (
    select p.invoice_id, p.payment_ledger_id, p.amount_cents, p.matched_at,
           coalesce((select le.amount_cents from public.ledger_entries le
                      where le.id = p.credit_ledger_id and le.kind = 'credit' and le.category = 'adjustment'
                        and le.created_at < p_cutoff), 0) as kept_cents,
           p.booked_at is not null as counted,
           p.event_id is not null and p.booked_at is null
             and coalesce(public.invoice_match_event_status_at(p.event_id, p_cutoff) = 'pending', false) as waiting
      from public.invoice_members_counted_payments_at(p_workspace_id, p_member_ids, p_cutoff) p
  ),
  paid as (
    select pt.invoice_id,
           coalesce(sum(pt.amount_cents) filter (where not pt.waiting), 0) as paid_cents,
           coalesce(sum(pt.kept_cents) filter (where not pt.waiting), 0) as kept_cents,
           bool_or(pt.counted) as counted,
           jsonb_agg(jsonb_build_object(
                       'payment_id', pt.payment_ledger_id, 'on', pt.matched_at,
                       'amount_cents', pt.amount_cents, 'awaiting_approval', pt.waiting)
                     order by pt.matched_at, pt.payment_ledger_id) as allocations
      from parts pt group by pt.invoice_id
  ),
  spent as (
    select pt.payment_ledger_id, sum(pt.amount_cents) as cents from parts pt group by pt.payment_ledger_id
  ),
  due as (
    select d.*, p.allocations,
           -- a credit note is no credit for what its written-off invoice used up of it
           case when d.total_cents < 0 and not d.closed then public.credit_note_used_up_cents(d.id, p_cutoff) else 0 end
           + case
             when d.closed then 0
             -- paid by money that came before this day and was entered or approved after it: the match did not say so yet
             when d.total_cents > 0 and p.counted and (m.id is null or m.status = 'pending')
               then greatest(d.total_cents - p.paid_cents + p.kept_cents, 0)
             when m.id is null then d.total_cents
             when m.status = 'pending' then d.total_cents
             when m.writeoff_at < p_cutoff then 0
             -- a credit note keeps what was not paid back on it
             when d.total_cents < 0 then least(d.total_cents + case when m.resolution = 'refunded' then abs(m.paid_cents)
                                                                    else abs(d.total_cents) end, 0)
             -- an invoice keeps what its payments did not cover, also once it is settled: its credit note, a line of
             -- its own below zero, covers that. The match says what is paid where the parts do not (an old record).
             else greatest(d.total_cents - greatest(coalesce(p.paid_cents, 0), m.paid_cents) + coalesce(p.kept_cents, 0), 0)
           end as still_due,
           case
             when d.total_cents < 0 then 'credit_note'
             when p.counted and (m.id is null or m.status = 'pending') then 'partly_paid'
             when m.id is not null and m.status = 'pending'
               then 'awaiting_approval'
             when m.id is not null then 'partly_paid'
             else 'open'
           end as state
      from docs d
      left join public.invoice_members_matches_at(p_workspace_id, p_member_ids, p_cutoff) m on m.invoice_id = d.id
      left join paid p on p.invoice_id = d.id
  ),
  notes as (
    select c.member_id, c.credit_of_invoice_id, c.currency, -sum(c.still_due) as cents
      from due c where c.still_due < 0 and c.credit_of_invoice_id is not null group by 1, 2, 3
  ),
  -- An invoice whose rest its own credit notes cover: nothing of it is to be collected.
  lines as (
    select x.*, x.still_due > 0 and x.still_due <= coalesce(n.cents, 0) as credited
      from due x
      left join notes n on n.credit_of_invoice_id = x.id and n.member_id = x.member_id and n.currency = x.currency
     where x.still_due <> 0
  ),
  credits as (
    select le.id, le.member_id, le.category, le.description, le.occurred_on, le.created_at,
           le.amount_cents - coalesce(sp.cents, 0) as left_cents
      from public.ledger_entries le
      left join spent sp on sp.payment_ledger_id = le.id
     where le.workspace_id = p_workspace_id and le.member_id = any (p_member_ids)
       and le.kind = 'credit' and le.category in ('payment', 'adjustment')
       and le.created_at < p_cutoff
       and not exists (select 1 from public.ledger_charge_moves cm where cm.reversal_ledger_id = le.id)
       -- the credit of a cancelled rental whose charge no invoice took: the customer never owed it
       and not exists (select 1 from public.reservation_charges rc
                        where rc.ledger_reversal_id = le.id
                          and public.reservation_charge_month_invoice(rc, p_cutoff) is null)
       and not exists (select 1 from public.ledger_credit_moves cm
                        where cm.from_credit_id = le.id and cm.moved_at < p_cutoff)
       and not exists (select 1 from public.ledger_credit_moves cm
                        where cm.reversal_ledger_id = le.id and cm.moved_at < p_cutoff)
       and not exists (select 1 from public.counter_payment_reversals pr
                        where pr.payment_ledger_id = le.id and pr.reversed_at < p_cutoff)
       and not exists (select 1 from public.bank_line_payment_reversals br
                        where br.payment_ledger_id = le.id and coalesce(br.happened_at, br.created_datetime) < p_cutoff)
       and not exists (select 1 from public.invoices i
                        where le.allocation_mode = 'legacy' and i.workspace_id = p_workspace_id and i.member_id = le.member_id
                          and i.period = le.period and i.issued_at > le.created_at
                          and i.issued_at < p_cutoff
                          and (i.voided_at is null or i.voided_at >= p_cutoff))
  )
  select d.member_id, d.currency, 'invoice', d.id, d.still_due::bigint, d.issued_at, d.number,
         jsonb_build_object(
           'invoice_id', d.id, 'number', d.number, 'issued_at', d.issued_at,
           'due_on', (select mt.due_on from public.invoice_maturities mt where mt.invoice_id = d.id), 'total_cents', d.total_cents,
           'still_due_cents', d.still_due, 'state', d.state, 'credited', d.credited,
           'allocations', coalesce(d.allocations, '[]'::jsonb))
    from lines d
  union all
  select c.member_id, w.currency_code, 'credit', c.id, -c.left_cents::bigint, c.created_at, c.id::text,
         jsonb_build_object(
           'ledger_id', c.id, 'category', c.category, 'description', c.description,
           'on', coalesce(c.occurred_on, c.created_at::date), 'left_cents', c.left_cents)
    from credits c, public.workspaces w
   where w.id = p_workspace_id and c.left_cents > 0;
end
$function$
