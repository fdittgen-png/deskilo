-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (the same answers sooner; no operation changes its parameters or what it says)
--
-- The check of a period (period_check_v1) reads the customers' statements in one go. It asked for each customer's statement
-- twice, at the start and at the end of the period: 4 000 readings for 2 000 customers, half of the time of the whole check,
-- which a signed-in person's request has to end within 8 seconds.
--   * customer_statement_items_of says what stands on the statements of many customers. It is the one place that knows;
--     customer_statement_items, for one customer, asks it.
--   * invoice_members_matches_at and invoice_members_match_payments_at read the past of their matches the same way.

-- ── the matches of many customers as they were ──────────────────────────
-- The payment parts of these customers, those on their invoices and those of their money, as they were at p_cutoff. For many
-- customers at once, because each reading starts anew in the history. In plpgsql its plan is kept, and `= any (array(...))`
-- has the index answer whatever the planner expects, for one customer as for thousands.
CREATE OR REPLACE FUNCTION public.invoice_members_match_payments_at(p_workspace_id uuid, p_member_ids uuid[], p_cutoff timestamp with time zone)
 RETURNS SETOF invoice_match_payments
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  return query select (jsonb_populate_record(null::public.invoice_match_payments, h.image)).*
    from (select distinct on (s.subject_id) s.*
            from (select x.* from public.invoice_match_history x
                   where x.workspace_id = p_workspace_id and x.subject = 'part' and x.at < p_cutoff
                     and x.invoice_id = any (array(select i.id from public.invoices i
                                                    where i.workspace_id = p_workspace_id and i.member_id = any (p_member_ids)))
                  union all
                  select x.* from public.invoice_match_history x
                   where x.workspace_id = p_workspace_id and x.subject = 'part' and x.at < p_cutoff
                     and x.subject_id = any (array(select h2.subject_id from public.invoice_match_history h2
                                                    where h2.workspace_id = p_workspace_id and h2.subject = 'part'
                                                      and (h2.image ->> 'payment_ledger_id')::uuid = any (array(
                                                        select le.id from public.ledger_entries le
                                                         where le.workspace_id = p_workspace_id and le.member_id = any (p_member_ids)
                                                           and le.kind = 'credit'))))) s
           order by s.subject_id, s.at desc, s.seq desc) h
   where h.op <> 'delete';
end
$function$;
revoke execute on function public.invoice_members_match_payments_at(uuid, uuid[], timestamptz) from public, anon, authenticated;

-- The match of each invoice of these customers as it was at p_cutoff, read at once for the same reason.
CREATE OR REPLACE FUNCTION public.invoice_members_matches_at(p_workspace_id uuid, p_member_ids uuid[], p_cutoff timestamp with time zone)
 RETURNS SETOF invoice_matches
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  return query select (jsonb_populate_record(null::public.invoice_matches, h.image)).*
    from (select distinct on (x.invoice_id) x.*
            from (select distinct on (s.subject_id) s.*
                    from public.invoice_match_history s
                   where s.workspace_id = p_workspace_id and s.subject = 'match' and s.at < p_cutoff
                     and s.invoice_id = any (array(select i.id from public.invoices i
                                                    where i.workspace_id = p_workspace_id and i.member_id = any (p_member_ids)))
                   order by s.subject_id, s.at desc, s.seq desc) x
           where x.op <> 'delete'
           order by x.invoice_id, x.at desc, x.seq desc) h;
end
$function$;
revoke execute on function public.invoice_members_matches_at(uuid, uuid[], timestamptz) from public, anon, authenticated;

-- The same for one customer.
-- restates 1307
create or replace function public.invoice_member_match_payments_at(p_workspace_id uuid, p_member_id uuid, p_cutoff timestamptz)
returns setof public.invoice_match_payments language plpgsql stable security definer set search_path = public as $fn$
begin
  return query select * from public.invoice_members_match_payments_at(p_workspace_id, array[p_member_id], p_cutoff);
end
$fn$;
revoke execute on function public.invoice_member_match_payments_at(uuid, uuid, timestamptz) from public, anon, authenticated;

-- restates 1307
create or replace function public.invoice_member_matches_at(p_workspace_id uuid, p_member_id uuid, p_cutoff timestamptz)
returns setof public.invoice_matches language plpgsql stable security definer set search_path = public as $fn$
begin
  return query select * from public.invoice_members_matches_at(p_workspace_id, array[p_member_id], p_cutoff);
end
$fn$;
revoke execute on function public.invoice_member_matches_at(uuid, uuid, timestamptz) from public, anon, authenticated;

-- ── what stands on a statement ──────────────────────────────────────────
-- Every invoice with something left on it and every credit with something left of it, of each of these customers, before
-- p_cutoff. The sums of the parts are made once and joined: looked up for every line, their time would grow with the square
-- of the customers.
create or replace function public.customer_statement_items_of(p_workspace_id uuid, p_member_ids uuid[], p_cutoff timestamptz)
returns table (member_id uuid, currency text, kind text, item_id uuid, amount_cents bigint, sort_at timestamptz, sort_key text, line jsonb)
language plpgsql stable security definer set search_path = public set plan_cache_mode = force_generic_plan as $fn$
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
           p.event_id is not null
             and coalesce(public.invoice_match_event_status_at(p.event_id, p_cutoff) = 'pending', false) as waiting
      from public.invoice_members_match_payments_at(p_workspace_id, p_member_ids, p_cutoff) p
  ),
  paid as (
    select pt.invoice_id,
           coalesce(sum(pt.amount_cents) filter (where not pt.waiting), 0) as paid_cents,
           coalesce(sum(pt.kept_cents) filter (where not pt.waiting), 0) as kept_cents,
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
       -- the credit of a cancelled rental whose charge no invoice took: the customer never owed it
       and not exists (select 1 from public.reservation_charges rc
                        where rc.ledger_reversal_id = le.id
                          and public.reservation_charge_month_invoice(rc, p_cutoff) is null)
       and not exists (select 1 from public.ledger_credit_moves cm
                        where cm.from_credit_id = le.id and cm.created_datetime < p_cutoff)
       and not exists (select 1 from public.ledger_credit_moves cm
                        where cm.reversal_ledger_id = le.id and cm.created_datetime < p_cutoff)
       and not exists (select 1 from public.counter_payment_reversals pr
                        where pr.payment_ledger_id = le.id and pr.reversed_at < p_cutoff)
       and not exists (select 1 from public.bank_line_payment_reversals br
                        where br.payment_ledger_id = le.id and br.created_datetime < p_cutoff)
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
$fn$;
revoke execute on function public.customer_statement_items_of(uuid, uuid[], timestamptz) from public, anon, authenticated;

-- What stands on the statement of one customer: the lines above, asked for one.
-- restates 1299
-- (as 1315 and 1325 patched it; the body moved into the function above)
create or replace function public.customer_statement_items(p_workspace_id uuid, p_member_id uuid, p_cutoff timestamptz)
returns table (currency text, kind text, item_id uuid, amount_cents bigint, sort_at timestamptz, sort_key text, line jsonb)
language sql stable security definer set search_path = public as $fn$
  select x.currency, x.kind, x.item_id, x.amount_cents, x.sort_at, x.sort_key, x.line
    from public.customer_statement_items_of(p_workspace_id, array[p_member_id], p_cutoff) x;
$fn$;
revoke execute on function public.customer_statement_items(uuid, uuid, timestamptz) from public, anon, authenticated;

-- ── the check ───────────────────────────────────────────────────────────
-- What the customers owed at both ends of the period and what moved between, as before; the statements of all of them are
-- read once for each end.
-- restates 1307
CREATE OR REPLACE FUNCTION public.period_check_receivables(p_workspace_id uuid, p_issuer_site_id uuid, p_a timestamp with time zone, p_b timestamp with time zone)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  -- everybody who was billed, or whose money was received, before p_b; read first, so that their statements are one reading
  v_customers uuid[] := array(
    select i.member_id from public.invoices i where i.workspace_id = p_workspace_id and i.issued_at < p_b
    union
    select le.member_id from public.ledger_entries le where le.workspace_id = p_workspace_id and le.kind = 'credit' and le.created_at < p_b);
  v_unassigned boolean := public.period_check_takes_unassigned(p_workspace_id, p_issuer_site_id);
begin
  return (with rows as (
    select x.member_id, x.currency, x.kind, x.item_id, 'opening' as what, case x.kind when 'credit' then -x.amount_cents else x.amount_cents end as cents
      from public.customer_statement_items_of(p_workspace_id, v_customers, p_a) x
    union all
    select x.member_id, x.currency, x.kind, x.item_id, 'closing', case x.kind when 'credit' then -x.amount_cents else x.amount_cents end
      from public.customer_statement_items_of(p_workspace_id, v_customers, p_b) x
    union all
    select m.member_id, m.currency, m.kind, m.item_id, m.what, m.amount_cents from public.period_check_moves(p_workspace_id, p_a, p_b) m
  ), r as materialized (
    select member_id, currency, kind, item_id, what, sum(cents)::bigint as cents from rows group by 1, 2, 3, 4, 5
  ), names (kind, what) as (
    values ('invoice', 'invoiced'), ('invoice', 'credited'), ('invoice', 'voided'), ('invoice', 'grouped'), ('invoice', 'paid'), ('invoice', 'overpaid'),
           ('invoice', 'refunded'), ('invoice', 'reopened'), ('invoice', 'written_off'),
           ('credit', 'received'), ('credit', 'credited'), ('credit', 'applied'), ('credit', 'freed'), ('credit', 'moved'), ('credit', 'reversed'), ('credit', 'deducted')
  ), sums as (
    select c.currency, k.kind,
           coalesce(sum(r.cents) filter (where r.what = 'opening'), 0) as opening, coalesce(sum(r.cents) filter (where r.what = 'closing'), 0) as closing,
           (select jsonb_object_agg(n.what, coalesce((select sum(y.cents) from r y where y.currency = c.currency and y.kind = k.kind and y.what = n.what), 0))
              from names n where n.kind = k.kind) as moves
      from (select distinct r.currency from r) c cross join (values ('invoice'), ('credit')) k(kind)
      left join r on r.currency = c.currency and r.kind = k.kind
     group by 1, 2
  ), items as (
    select r.member_id, r.currency, r.kind, r.item_id,
           coalesce(sum(r.cents) filter (where r.what = 'opening'), 0) as opening, coalesce(sum(r.cents) filter (where r.what = 'closing'), 0) as closing,
           coalesce(sum(r.cents) filter (where r.what not in ('opening', 'closing')), 0) as moved
      from r group by 1, 2, 3, 4
  ), differences as (
    select x.*, i.number, i.issued_at, le.description, le.created_at
      from items x left join public.invoices i on x.kind = 'invoice' and i.id = x.item_id
      left join public.ledger_entries le on x.kind = 'credit' and le.id = x.item_id
     where x.opening + x.moved <> x.closing
  ), elsewhere as (
    -- what the other sites of the business have billed: part of the customers' accounts, not of this issuer's books
    select x.currency, count(*) as documents, sum(x.opening) as opening, sum(x.moved) as moved, sum(x.closing) as closing
      from items x join public.invoices i on i.id = x.item_id
     where x.kind = 'invoice' and not (i.site_id is not distinct from p_issuer_site_id or (i.site_id is null and v_unassigned)) group by 1
  )
  select jsonb_build_object(
    'state', case when exists (select 1 from differences) then 'differences' else 'clean' end,
    'reconstructed_before', p_a < public.invoice_match_history_from(p_workspace_id),
    'currencies', coalesce((select jsonb_agg(jsonb_build_object('currency', s.currency, 'opening_cents', s.opening, 'movements', s.moves, 'closing_cents', s.closing,
        'unspent', (select jsonb_build_object('opening_cents', u.opening, 'movements', u.moves, 'closing_cents', u.closing)
                      from sums u where u.currency = s.currency and u.kind = 'credit')) order by s.currency)
      from sums s where s.kind = 'invoice'), '[]'::jsonb),
    'differences', coalesce((select jsonb_agg(jsonb_build_object('reason', 'does_not_add_up', 'customer_id', d.member_id, 'kind', d.kind, 'document_id', d.item_id,
        'number', coalesce(d.number, ''), 'reference', coalesce(d.description, ''), 'currency', d.currency, 'opening_cents', d.opening, 'moved_cents', d.moved,
        'closing_cents', d.closing, 'difference_cents', d.closing - d.opening - d.moved)
        order by d.currency, d.kind desc, coalesce(d.issued_at, d.created_at), d.item_id) from differences d), '[]'::jsonb),
    'known', coalesce((select jsonb_agg(jsonb_build_object('reason', 'other_site', 'currency', e.currency, 'documents', e.documents, 'opening_cents', e.opening,
        'moved_cents', e.moved, 'closing_cents', e.closing) order by e.currency) from elsewhere e), '[]'::jsonb)));
end
$function$;
revoke execute on function public.period_check_receivables(uuid, uuid, timestamptz, timestamptz) from public, anon, authenticated;

select public.set_deskilo_schema_version(1409);
