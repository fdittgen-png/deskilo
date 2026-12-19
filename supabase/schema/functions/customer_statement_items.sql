-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.customer_statement_items(p_workspace_id uuid, p_member_id uuid, p_cutoff timestamp with time zone)
 RETURNS TABLE(currency text, kind text, item_id uuid, amount_cents bigint, sort_at timestamp with time zone, sort_key text, line jsonb)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
    with docs as (
      select i.id, i.number, i.currency, i.issued_at, i.total_cents,
             (select mt.due_on from public.invoice_maturities mt where mt.invoice_id = i.id) as due_on,
             (i.voided_at is not null and i.voided_at < p_cutoff)
             or exists (select 1 from public.invoices s
                         where s.id = i.settled_by_invoice_id and s.issued_at < p_cutoff) as closed
        from public.invoices i
       where i.workspace_id = p_workspace_id and i.member_id = p_member_id
         and i.issued_at < p_cutoff and i.total_cents <> 0
    ),
    -- The parts allocated by the cutoff, and whether each awaits approval.
    parts as (
      select p.invoice_id, p.payment_ledger_id, p.amount_cents, p.matched_at,
             coalesce(public.invoice_match_event_status_at(p.event_id, p_cutoff) = 'pending', false) as waiting
        from public.invoice_member_match_payments_at(p_workspace_id, p_member_id, p_cutoff) p
    ),
    due as (
      select d.*,
             case
               when d.closed then 0
               when m.id is null then d.total_cents
               when m.status = 'pending' then d.total_cents
               when m.resolution = 'under_accepted'
                    and (m.writeoff_at is null or m.writeoff_at >= p_cutoff)
                 then d.total_cents - coalesce((select sum(pt.amount_cents) from parts pt
                                                 where pt.invoice_id = d.id and not pt.waiting), 0)
               else 0
             end as still_due,
             case
               when d.total_cents < 0 then 'credit_note'
               when m.id is not null and m.status = 'pending'
                 then 'awaiting_approval'
               when m.id is not null then 'partly_paid'
               else 'open'
             end as state
        from docs d
        left join public.invoice_member_matches_at(p_workspace_id, p_member_id, p_cutoff) m on m.invoice_id = d.id
    ),
    credits as (
      select le.id, le.category, le.description, le.occurred_on, le.created_at,
             le.amount_cents - coalesce((select sum(pt.amount_cents) from parts pt
                                          where pt.payment_ledger_id = le.id), 0) as left_cents
        from public.ledger_entries le
       where le.workspace_id = p_workspace_id and le.member_id = p_member_id
         and le.kind = 'credit' and le.category in ('payment', 'adjustment')
         and le.created_at < p_cutoff
         and not exists (select 1 from public.ledger_credit_moves cm
                          where (cm.from_credit_id = le.id or cm.reversal_ledger_id = le.id)
                            and cm.created_datetime < p_cutoff)
         and not exists (select 1 from public.counter_payment_reversals pr
                          where pr.payment_ledger_id = le.id and pr.reversed_at < p_cutoff)
         and not exists (select 1 from public.bank_line_payment_reversals br
                          where br.payment_ledger_id = le.id and br.created_datetime < p_cutoff)
         and not exists (select 1 from public.invoices i
                          where le.allocation_mode = 'legacy' and i.workspace_id = p_workspace_id and i.member_id = p_member_id
                            and i.period = le.period and i.issued_at > le.created_at
                            and i.issued_at < p_cutoff
                            and (i.voided_at is null or i.voided_at >= p_cutoff))
    )
  select d.currency, 'invoice', d.id, d.still_due::bigint, d.issued_at, d.number,
         jsonb_build_object(
           'invoice_id', d.id, 'number', d.number, 'issued_at', d.issued_at,
           'due_on', d.due_on, 'total_cents', d.total_cents,
           'still_due_cents', d.still_due, 'state', d.state,
           'allocations', coalesce((
             select jsonb_agg(jsonb_build_object(
                      'payment_id', pt.payment_ledger_id, 'on', pt.matched_at,
                      'amount_cents', pt.amount_cents, 'awaiting_approval', pt.waiting)
                      order by pt.matched_at, pt.payment_ledger_id)
               from parts pt where pt.invoice_id = d.id), '[]'::jsonb))
    from due d where d.still_due <> 0
  union all
  select w.currency_code, 'credit', c.id, -c.left_cents::bigint, c.created_at, c.id::text,
         jsonb_build_object(
           'ledger_id', c.id, 'category', c.category, 'description', c.description,
           'on', coalesce(c.occurred_on, c.created_at::date), 'left_cents', c.left_cents)
    from credits c, public.workspaces w
   where w.id = p_workspace_id and c.left_cents > 0;
$function$
