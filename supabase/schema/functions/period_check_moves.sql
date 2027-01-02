-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.period_check_moves(p_workspace_id uuid, p_a timestamp with time zone, p_b timestamp with time zone)
 RETURNS TABLE(member_id uuid, currency text, kind text, item_id uuid, what text, amount_cents bigint)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with docs as materialized (
    select i.id, i.member_id, i.currency, i.total_cents::bigint as total, i.issued_at, i.voided_at, coalesce(i.kind, '') = 'settlement' as grouping,
           s.issued_at as grouped_at
      from public.invoices i left join public.invoices s on s.id = i.settled_by_invoice_id
     where i.workspace_id = p_workspace_id and i.total_cents <> 0
  ), money as materialized (
    select le.id, le.member_id, le.amount_cents::bigint as amount, le.created_at, le.period, le.allocation_mode, le.category
      from public.ledger_entries le
     where le.workspace_id = p_workspace_id and le.kind = 'credit' and le.category in ('payment', 'adjustment', 'expense')
       -- an expense that came and went onto an invoice between the two instants is told by that invoice alone
       and (le.category <> 'expense' or le.created_at < p_a or public.credit_held_by(le.id, p_b) is null)
       and not exists (select 1 from public.ledger_charge_moves cm where cm.reversal_ledger_id = le.id)
  ), used as materialized (
    -- one use of a payment: taken from it at taken_at, paying the invoice from pays_at (null while it waits for approval,
    -- or was refused), given back at back_at
    select p.invoice_id, p.payment_ledger_id as money_id, p.amount_cents::bigint as amount, p.credit_ledger_id as kept_id, p.resolution,
           case when p.booked_at is not null then greatest(p.matched_at, (select y.created_at from money y where y.id = p.payment_ledger_id))
                else p.matched_at end as taken_at,
           case when e.status = 'pending' then null when p.booked_at is not null then p.matched_at else coalesce(e.decided_at, p.matched_at) end as pays_at, null::timestamptz as back_at
      from public.invoice_match_payments p left join public.events e on e.id = p.event_id
     where p.workspace_id = p_workspace_id
    union all
    -- undone from its bank line: the part is gone, its record tells when it was applied and when it was undone
    select u.invoice_id, u.payment_ledger_id, u.amount_cents, null, u.resolution, coalesce(e.created_at, u.matched_at),
           coalesce(e.decided_at, u.matched_at), coalesce(u.happened_at, u.created_datetime)
      from public.bank_line_unmatches u left join public.events e on e.id = u.original_event_id
     where u.workspace_id = p_workspace_id
    union all
    -- reversed at the till: the event of the reversal holds the amount of the part and names the event that applied it
    select r.invoice_id, r.payment_ledger_id, coalesce((v.payload ->> 'amount_cents')::bigint, r.amount_minor), null, v.payload ->> 'resolution',
           coalesce(e.created_at, m.created_at), coalesce(e.decided_at, m.created_at), r.reversed_at
      from public.counter_payment_reversals r
      join money m on m.id = r.payment_ledger_id
      join public.events v on v.id = r.reversal_event_id
      left join public.events e on e.id = (v.payload ->> 'original_event_id')::uuid
     where r.workspace_id = p_workspace_id
    union all
    -- refused: the payment was reserved until the decision and never paid the invoice
    select (e.payload ->> 'invoice_id')::uuid, (e.payload ->> 'payment_ledger_id')::uuid, (e.payload ->> 'paid_cents')::bigint, null, null,
           e.created_at, null, e.decided_at
      from public.events e
     where e.workspace_id = p_workspace_id and e.type = 'invoice_payment' and e.status not in ('pending', 'confirmed')
       and e.payload ->> 'payment_ledger_id' is not null and e.decided_at is not null
       and not exists (select 1 from public.invoice_match_payments p where p.event_id = e.id)
  ), backed as materialized (
    -- what is kept of a payment as a new credit does not pay the invoice
    select u.*, k.amount as kept, case when exists (select 1 from public.invoice_match_payments q
                                           where q.invoice_id = u.invoice_id and q.payment_ledger_id = u.money_id and q.booked_at is not null) then u.pays_at
                             when u.pays_at is not null then greatest(k.created_at, u.pays_at) end as kept_at
      from used u join money m on m.id = u.money_id left join money k on k.id = u.kept_id
  ), paid_back as materialized (
    -- an approved expense paid back to its customer, in whole or in part, and a payment of it taken back
    select m.id as money_id, a.amount_cents::bigint as amount, coalesce(a.happened_at, a.created_datetime) as at
      from money m join public.purchase_obligations o on o.legacy_member_credit_id = m.id
      join public.purchase_settlement_allocations a on a.workspace_id = o.workspace_id and a.obligation_id = o.id
     where m.category = 'expense'
  ), matches as (
    select m.invoice_id, d.total, m.paid_cents::bigint as paid, m.writeoff_at, m.resolution,
           case when e.status = 'pending' then null else coalesce(e.decided_at, m.matched_at) end as at,
           exists (select 1 from money y where y.id = coalesce(m.payment_ledger_id, m.credit_ledger_id)) as has_payment,
           exists (select 1 from public.invoice_match_payments p where p.invoice_id = m.invoice_id) as has_parts
      from public.invoice_matches m join docs d on d.id = m.invoice_id left join public.events e on e.id = m.event_id
     where m.workspace_id = p_workspace_id and m.status = 'confirmed'
  ), over as (
    -- More than the invoice asked for, accepted with a note: the invoice is paid, it does not turn negative. Only where
    -- a part says so, otherwise the excess is a mistake and must show.
    select d.id, x.at_a, x.at_b
      from docs d
      cross join lateral (
        select greatest(coalesce(sum(b.amount - coalesce(b.kept, 0)) filter (where b.pays_at < p_a and (b.back_at is null or b.back_at >= p_a)), 0) - d.total, 0) as at_a,
               greatest(coalesce(sum(b.amount - coalesce(b.kept, 0)) filter (where b.pays_at < p_b and (b.back_at is null or b.back_at >= p_b)), 0) - d.total, 0) as at_b
          from backed b where b.invoice_id = d.id) x
     where d.total > 0 and d.id in (select b.invoice_id from backed b where b.resolution = 'over_forced')
  ), used_up as (
    -- the part of a credit note its written-off invoice used up; a credit note cancelled or grouped later gives it back
    select d.id, greatest(d.issued_at, m.writeoff_at) as at, case when d.voided_at is not null then 'voided' else 'grouped' end as gone,
           coalesce(d.voided_at, d.grouped_at) as gone_at,
           public.credit_note_used_up_cents(d.id, coalesce(d.voided_at, d.grouped_at, 'infinity')) as cents
      from docs d join public.invoices c on c.id = d.id join matches m on m.invoice_id = c.credit_of_invoice_id
     where d.total < 0 and m.writeoff_at is not null
  ), on_docs (id, what, at, amount) as (
    -- a grouping replaces its invoices by one of the same amount: both sides are 'grouped' and add up to nothing
    select d.id, case when d.grouping then 'grouped' when d.total < 0 then 'credited' else 'invoiced' end, d.issued_at, d.total from docs d
    union all select d.id, case when d.grouping then 'grouped' else 'voided' end, d.voided_at, -d.total from docs d
    union all select d.id, 'grouped', d.grouped_at, -d.total from docs d
    union all select b.invoice_id, 'paid', b.pays_at, -b.amount from backed b
    union all select b.invoice_id, 'paid', b.kept_at, b.kept from backed b
    union all select b.invoice_id, 'reopened', b.back_at, b.amount from backed b where b.pays_at is not null
    -- a match older than its parts says itself what was paid, and named the payment as its credit
    union all select m.invoice_id, 'paid', m.at, -least(m.paid, m.total) from matches m where m.total > 0 and not m.has_parts and m.has_payment
    union all select m.invoice_id, 'written_off', m.writeoff_at, -greatest(m.total - m.paid, 0) from matches m where m.total > 0
    union all select u.id, 'written_off', u.at, u.cents from used_up u
    union all select u.id, u.gone, u.gone_at, -u.cents from used_up u
    -- a credit note is used up by what was paid back on it; one settled in another way is used up whole
    union all select m.invoice_id, 'refunded', m.at, -m.total from matches m where m.total < 0 and m.resolution <> 'refunded'
    union all select r.invoice_id, 'refunded', coalesce(e.decided_at, r.paid_at), least(r.amount_cents, -d.total)
                from public.credit_note_refunds r join docs d on d.id = r.invoice_id left join public.events e on e.id = r.event_id
               where r.workspace_id = p_workspace_id and r.status = 'confirmed' and d.total < 0
                 and exists (select 1 from public.ledger_entries l where l.id = r.ledger_id)
  ), rests as (
    -- What is left of a customer's money at both instants, and whether it left the account as a whole by then: moved to
    -- another customer, reversed, or deducted on an invoice of its period (as payments were before they were assigned).
    select m.*, r.rest_a, r.rest_b, g.gone_at, g.what, coalesce(g.gone_at < p_a, false) or coalesce(x.at_a, false) as gone_a,
           coalesce(g.gone_at < p_b, false) or coalesce(x.at_b, false) as gone_b
      from money m
      cross join lateral (
        select m.amount - coalesce(sum(b.amount) filter (where b.taken_at < p_a and (b.back_at is null or b.back_at >= p_a)), 0) - coalesce((select sum(pb.amount) from paid_back pb where pb.money_id = m.id and pb.at < p_a), 0) as rest_a,
               m.amount - coalesce(sum(b.amount) filter (where b.taken_at < p_b and (b.back_at is null or b.back_at >= p_b)), 0) - coalesce((select sum(pb.amount) from paid_back pb where pb.money_id = m.id and pb.at < p_b), 0) as rest_b
          from backed b where b.money_id = m.id) r
      left join lateral (
        select y.at as gone_at, y.what from (
          select c.moved_at as at, 'moved' as what from public.ledger_credit_moves c where m.id in (c.from_credit_id, c.reversal_ledger_id)
          union all select c.reversed_at, 'reversed' from public.counter_payment_reversals c where c.payment_ledger_id = m.id
          union all select coalesce(c.happened_at, c.created_datetime), 'reversed' from public.bank_line_payment_reversals c where c.payment_ledger_id = m.id) y
         order by y.at limit 1) g on true
      left join lateral (
        select public.credit_held_by(m.id, p_a) is not null as at_a, public.credit_held_by(m.id, p_b) is not null as at_b) x on true
     where m.created_at < p_b
  ), on_money (id, what, at, amount) as (
    select m.id, case when m.category = 'expense' or m.id in (select b.kept_id from backed b)
                        or exists (select 1 from public.credit_note_refunds r where r.ledger_id = m.id and r.way = 'credit') then 'credited' else 'received' end, m.created_at, m.amount from money m
    union all select b.money_id, 'applied', b.taken_at, -b.amount from backed b
    union all select b.money_id, 'freed', b.back_at, b.amount from backed b
    union all select pb.money_id, 'refunded', pb.at, -pb.amount from paid_back pb
  )
  select d.member_id, d.currency, 'invoice', d.id, o.what, o.amount
    from on_docs o join docs d on d.id = o.id where o.at >= p_a and o.at < p_b and o.amount <> 0
  union all
  select d.member_id, d.currency, 'invoice', d.id, 'overpaid', o.at_b - o.at_a from over o join docs d on d.id = o.id where o.at_b <> o.at_a
  union all
  select m.member_id, w.currency_code, 'credit', m.id, o.what, o.amount
    from on_money o join money m on m.id = o.id join public.workspaces w on w.id = p_workspace_id
   where o.at >= p_a and o.at < p_b and o.amount <> 0
  union all
  select r.member_id, w.currency_code, 'credit', r.id, coalesce(r.what, 'deducted'),
         case when r.gone_a and r.created_at < p_a then r.rest_a else 0 end - case when r.gone_b then r.rest_b else 0 end
    from rests r join public.workspaces w on w.id = p_workspace_id
   where case when r.gone_a and r.created_at < p_a then r.rest_a else 0 end <> case when r.gone_b then r.rest_b else 0 end;
$function$
