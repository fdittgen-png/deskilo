-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
--
-- Whether a period adds up, before its figures go to the accountant, or the documents where it does not.
-- period_check_v1 reads and never repairs. Its answer has five sections, each clean, with differences or unavailable:
--   * receivables: what was owed at the start, what moved, what is owed at the end, per currency;
--   * postings:    the documents of the period that the books have no entry for;
--   * provider:    money a payment provider captured that no ledger entry has;
--   * checks:      what reconcile_workspace finds, for the documents of the period;
--   * exports:     the documents of the period that no export has carried since they last changed.
-- The first section compares two sources. What was owed at an instant is what the customer statement says, which reads
-- the HISTORY of the matches; what moved is read from the RECORDS as they stand: documents, ledger entries, payment
-- parts, undone payments. Were both read from the same rows, a difference could never show.

-- Whether a document that names no site is this issuer's, by the rule of compute_postings: it is the default site's, or
-- anybody's where the business has no default site.
create or replace function public.period_check_takes_unassigned(p_workspace_id uuid, p_issuer_site_id uuid)
returns boolean language sql stable security definer set search_path = public as $fn$
  select coalesce((select s.is_default from public.sites s where s.id = p_issuer_site_id and s.workspace_id = p_workspace_id), false)
         or (public.default_site(p_workspace_id)).id is null;
$fn$;
revoke execute on function public.period_check_takes_unassigned(uuid, uuid) from public, anon, authenticated;

-- The matches and the payment parts of one customer as they were at an instant: the same rows as before, found faster.
-- The check asks for them twice for every customer. As SQL functions they were planned again on every call, and the parts
-- were looked for among those of the whole business; as plpgsql their plans are kept, and `= any (array(...))` has the
-- index answer whatever the planner expects. 2 000 customers took three times as long before.
-- restates 0751
create or replace function public.invoice_member_match_payments_at(p_workspace_id uuid, p_member_id uuid, p_cutoff timestamptz)
returns setof public.invoice_match_payments language plpgsql stable security definer set search_path = public as $fn$
begin
  return query select (jsonb_populate_record(null::public.invoice_match_payments, h.image)).*
    from (select distinct on (s.subject_id) s.*
            from (select x.* from public.invoice_match_history x
                   where x.workspace_id = p_workspace_id and x.subject = 'part' and x.at < p_cutoff
                     and x.invoice_id = any (array(select i.id from public.invoices i
                                                    where i.workspace_id = p_workspace_id and i.member_id = p_member_id))
                  union all
                  select x.* from public.invoice_match_history x
                   where x.workspace_id = p_workspace_id and x.subject = 'part' and x.at < p_cutoff
                     and x.subject_id = any (array(select h2.subject_id from public.invoice_match_history h2
                                                    where h2.workspace_id = p_workspace_id and h2.subject = 'part'
                                                      and (h2.image ->> 'payment_ledger_id')::uuid = any (array(
                                                        select le.id from public.ledger_entries le
                                                         where le.workspace_id = p_workspace_id and le.member_id = p_member_id
                                                           and le.kind = 'credit'))))) s
           order by s.subject_id, s.at desc, s.seq desc) h
   where h.op <> 'delete';
end
$fn$;
revoke execute on function public.invoice_member_match_payments_at(uuid, uuid, timestamptz) from public, anon, authenticated;

-- restates 0751
create or replace function public.invoice_member_matches_at(p_workspace_id uuid, p_member_id uuid, p_cutoff timestamptz)
returns setof public.invoice_matches language plpgsql stable security definer set search_path = public as $fn$
begin
  return query select (jsonb_populate_record(null::public.invoice_matches, h.image)).*
    from (select distinct on (x.invoice_id) x.*
            from (select distinct on (s.subject_id) s.*
                    from public.invoice_match_history s
                   where s.workspace_id = p_workspace_id and s.subject = 'match' and s.at < p_cutoff
                     and s.invoice_id = any (array(select i.id from public.invoices i
                                                    where i.workspace_id = p_workspace_id and i.member_id = p_member_id))
                   order by s.subject_id, s.at desc, s.seq desc) x
           where x.op <> 'delete'
           order by x.invoice_id, x.at desc, x.seq desc) h;
end
$fn$;
revoke execute on function public.invoice_member_matches_at(uuid, uuid, timestamptz) from public, anon, authenticated;

-- A customer's statement finds the parts of a payment by the payment that each kept image names. Without an index it reads
-- the image of every part of the business for every customer, and the check reads every customer twice.
create index if not exists invoice_match_history_part_payment
  on public.invoice_match_history (((image ->> 'payment_ledger_id')::uuid)) where subject = 'part';

-- ── what moved, from the records ────────────────────────────────────────
-- Every movement of what customers owe ('invoice', signed as the document is) and of their money not yet used
-- ('credit', positive), at or after p_a and before p_b. It must never read invoice_match_history: that is the source of
-- the amounts it is compared with. A payment part counts only where the ledger still has its payment.
create or replace function public.period_check_moves(p_workspace_id uuid, p_a timestamptz, p_b timestamptz)
returns table (member_id uuid, currency text, kind text, item_id uuid, what text, amount_cents bigint)
language sql stable security definer set search_path = public as $fn$
  with docs as materialized (
    select i.id, i.member_id, i.currency, i.total_cents::bigint as total, i.issued_at, i.voided_at, coalesce(i.kind, '') = 'settlement' as grouping,
           s.issued_at as grouped_at
      from public.invoices i left join public.invoices s on s.id = i.settled_by_invoice_id
     where i.workspace_id = p_workspace_id and i.total_cents <> 0
  ), money as materialized (
    select le.id, le.member_id, le.amount_cents::bigint as amount, le.created_at, le.period, le.allocation_mode, le.category
      from public.ledger_entries le
     where le.workspace_id = p_workspace_id and le.kind = 'credit' and le.category in ('payment', 'adjustment')
  ), used as materialized (
    -- one use of a payment: taken from it at taken_at, paying the invoice from pays_at (null while it waits for approval,
    -- or was refused), given back at back_at
    select p.invoice_id, p.payment_ledger_id as money_id, p.amount_cents::bigint as amount, p.credit_ledger_id as kept_id, p.resolution,
           p.matched_at as taken_at,
           case when e.status = 'pending' then null else coalesce(e.decided_at, p.matched_at) end as pays_at, null::timestamptz as back_at
      from public.invoice_match_payments p left join public.events e on e.id = p.event_id
     where p.workspace_id = p_workspace_id
    union all
    -- undone from its bank line: the part is gone, its record tells when it was applied and when it was undone
    select u.invoice_id, u.payment_ledger_id, u.amount_cents, null, u.resolution, coalesce(e.created_at, u.matched_at),
           coalesce(e.decided_at, u.matched_at), u.created_datetime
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
    select u.*, k.amount as kept, case when u.pays_at is not null then greatest(k.created_at, u.pays_at) end as kept_at
      from used u join money m on m.id = u.money_id left join money k on k.id = u.kept_id
  ), matches as (
    select m.invoice_id, d.total, m.paid_cents::bigint as paid, m.writeoff_at, m.resolution,
           case when e.status = 'pending' then null else coalesce(e.decided_at, m.matched_at) end as at,
           exists (select 1 from money y where y.id = coalesce(m.payment_ledger_id, m.credit_ledger_id)) as has_payment,
           exists (select 1 from public.ledger_entries l where l.id = m.credit_ledger_id) as has_payout,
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
    -- a credit note is used up by what was paid back on it; one settled in another way is used up whole
    union all select m.invoice_id, 'refunded', m.at, case when m.resolution = 'refunded' then least(abs(m.paid), -m.total) else -m.total end
                from matches m where m.total < 0 and (m.resolution <> 'refunded' or m.has_payout)
  ), rests as (
    -- What is left of a customer's money at both instants, and whether it left the account as a whole by then: moved to
    -- another customer, reversed, or deducted on an invoice of its period (as payments were before they were assigned).
    select m.*, r.rest_a, r.rest_b, g.gone_at, g.what, coalesce(g.gone_at < p_a, false) or coalesce(x.at_a, false) as gone_a,
           coalesce(g.gone_at < p_b, false) or coalesce(x.at_b, false) as gone_b
      from money m
      cross join lateral (
        select m.amount - coalesce(sum(b.amount) filter (where b.taken_at < p_a and (b.back_at is null or b.back_at >= p_a)), 0) as rest_a,
               m.amount - coalesce(sum(b.amount) filter (where b.taken_at < p_b and (b.back_at is null or b.back_at >= p_b)), 0) as rest_b
          from backed b where b.money_id = m.id) r
      left join lateral (
        select y.at as gone_at, y.what from (
          select c.created_datetime as at, 'moved' as what from public.ledger_credit_moves c where m.id in (c.from_credit_id, c.reversal_ledger_id)
          union all select c.reversed_at, 'reversed' from public.counter_payment_reversals c where c.payment_ledger_id = m.id
          union all select c.created_datetime, 'reversed' from public.bank_line_payment_reversals c where c.payment_ledger_id = m.id) y
         order by y.at limit 1) g on true
      left join lateral (
        select bool_or(i.issued_at < p_a and (i.voided_at is null or i.voided_at >= p_a)) as at_a,
               bool_or(i.issued_at < p_b and (i.voided_at is null or i.voided_at >= p_b)) as at_b
          from public.invoices i
         where m.allocation_mode = 'legacy' and i.workspace_id = p_workspace_id and i.member_id = m.member_id and i.period = m.period
           and i.issued_at > m.created_at) x on true
     where m.created_at < p_b
  ), on_money (id, what, at, amount) as (
    select m.id, case when m.id in (select b.kept_id from backed b) then 'credited' else 'received' end, m.created_at, m.amount from money m
    union all select b.money_id, 'applied', b.taken_at, -b.amount from backed b
    union all select b.money_id, 'freed', b.back_at, b.amount from backed b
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
$fn$;
revoke execute on function public.period_check_moves(uuid, timestamptz, timestamptz) from public, anon, authenticated;

-- ── the receivables ─────────────────────────────────────────────────────
-- Opening, movements and closing per currency, and every document or credit where they do not meet. A customer has one
-- account with the business, whichever site billed it, so this section is the whole business; what other sites billed is
-- named. No total of the differences is given: two that cancel out would read as none.
create or replace function public.period_check_receivables(p_workspace_id uuid, p_issuer_site_id uuid, p_a timestamptz, p_b timestamptz)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_unassigned boolean := public.period_check_takes_unassigned(p_workspace_id, p_issuer_site_id);
begin
  return (with customers as (
    select i.member_id from public.invoices i where i.workspace_id = p_workspace_id and i.issued_at < p_b
    union
    select le.member_id from public.ledger_entries le where le.workspace_id = p_workspace_id and le.kind = 'credit' and le.created_at < p_b
  ), rows as (
    select c.member_id, x.currency, x.kind, x.item_id, 'opening' as what, case x.kind when 'credit' then -x.amount_cents else x.amount_cents end as cents
      from customers c cross join lateral public.customer_statement_items(p_workspace_id, c.member_id, p_a) x
    union all
    select c.member_id, x.currency, x.kind, x.item_id, 'closing', case x.kind when 'credit' then -x.amount_cents else x.amount_cents end
      from customers c cross join lateral public.customer_statement_items(p_workspace_id, c.member_id, p_b) x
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
$fn$;

revoke execute on function public.period_check_receivables(uuid, uuid, timestamptz, timestamptz) from public, anon, authenticated;

-- ── the postings ────────────────────────────────────────────────────────
-- A document of the period without its entry, and whatever else keeps compute_postings from booking. A document is named
-- once: the reason it is blocked stands beside it. Three things look like gaps and are correct; they are 'known'.
create or replace function public.period_check_postings(p_workspace_id uuid, p_issuer_site_id uuid, p_from date, p_to date, p_tz text, p_utc_days datemultirange)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_books jsonb[] := '{}';
  v_from date := p_from;
  v_to date;
  v_unassigned boolean := public.period_check_takes_unassigned(p_workspace_id, p_issuer_site_id);
begin
  -- The books are read in runs of days of about 250 documents and payments each. Every entry belongs to one day, so the
  -- runs together hold what one reading of the whole period holds; one reading of thousands of entries takes far longer,
  -- as its time grows with the square of their number. The last run goes to the end of the period.
  for v_to in
    with days as (
      select x.day, count(*) as n from (
        select public.posting_day(i.issued_at, p_tz, p_utc_days) as day from public.invoices i where i.workspace_id = p_workspace_id
        union all
        select public.posting_day(m.matched_at, p_tz, p_utc_days) from public.invoice_matches m where m.workspace_id = p_workspace_id) x
       where x.day between p_from and p_to group by 1
    ), runs as (
      select d.day, (sum(d.n) over (order by d.day) - 1) / 250 as run from days d
    )
    select x.last from (select max(r.day) as last from runs r group by r.run) x where x.last < p_to
    union select p_to order by 1
  loop
    v_books := v_books || public.compute_postings(p_workspace_id, p_issuer_site_id, v_from, v_to);
    v_from := v_to + 1;
  end loop;

  return (with entries as materialized (
    select x.* from unnest(v_books) b cross join lateral jsonb_to_recordset(b -> 'postings') x(kind text, document_id uuid, lines jsonb)
  ), blockers as materialized (
    select distinct x.block, x.subject from unnest(v_books) b cross join lateral jsonb_to_recordset(b -> 'blockers') x(block text, subject text)
  ), docs as materialized (
    select i.id, i.number, i.issued_at, i.currency, i.total_cents, i.site_id is not distinct from p_issuer_site_id or (i.site_id is null and v_unassigned) as own
      from public.invoices i
     where i.workspace_id = p_workspace_id and i.voided_at is null and coalesce(i.kind, '') <> 'settlement' and i.total_cents <> 0
       and public.posting_day(i.issued_at, p_tz, p_utc_days) between p_from and p_to
  ), missing as materialized (
    -- a missing rate is named with the currency behind the number
    select d.*, (select b.block from blockers b where b.subject = d.number or b.subject = d.number || ' (' || d.currency || ')' limit 1) as block
      from docs d
     where d.own and not exists (select 1 from entries e where e.document_id = d.id and e.kind in ('invoice', 'credit_note'))
  ), differences (rank, at, entry) as (
    select 1, d.issued_at, jsonb_build_object('reason', 'no_posting', 'document_id', d.id, 'number', d.number, 'currency', d.currency,
                                              'total_cents', d.total_cents, 'block', coalesce(d.block, ''))
      from missing d
    union all
    select 2, null, jsonb_build_object('reason', 'blocked', 'block', b.block, 'subject', b.subject) from blockers b
     where not exists (select 1 from missing d where b.subject = d.number or b.subject = d.number || ' (' || d.currency || ')')
  ), waiting as (
    -- tax that a document of the period leaves waiting for a later month, or that an earlier document releases in this one
    select e.document_id, sum((l ->> 'credit_cents')::bigint - (l ->> 'debit_cents')::bigint) as cents
      from entries e cross join lateral jsonb_array_elements(e.lines) l
     where l ->> 'role' = 'vat_pending' group by 1
  ), late as (
    select v.invoice_id, sum(v.gross_cents - v.net_cents) as cents from public.vat_return_lines(p_workspace_id, p_from, p_to) v
     where v.correction group by 1
  ), known (rank, at, entry) as (
    select 1, d.issued_at, jsonb_build_object('reason', 'other_site', 'document_id', d.id, 'number', d.number, 'currency', d.currency, 'total_cents', d.total_cents)
      from docs d where not d.own
    union all
    select 2, i.issued_at, jsonb_build_object('reason', 'tax_point_other_month', 'document_id', i.id, 'number', i.number, 'currency', i.currency, 'tax_cents', w.cents)
      from waiting w join public.invoices i on i.id = w.document_id where w.cents <> 0
    union all
    -- a purchase has no number of ours
    select 3, i.issued_at, jsonb_build_object('reason', 'late_vat_correction', 'document_id', l.invoice_id, 'number', coalesce(i.number, ''), 'tax_cents', l.cents)
      from late l left join public.invoices i on i.id = l.invoice_id
  )
  select jsonb_build_object('state', case when exists (select 1 from differences) then 'differences' else 'clean' end,
    'differences', coalesce((select jsonb_agg(d.entry order by d.rank, d.at, d.entry ->> 'number', d.entry ->> 'subject') from differences d), '[]'::jsonb),
    'known', coalesce((select jsonb_agg(k.entry order by k.rank, k.at, k.entry ->> 'number', k.entry ->> 'document_id') from known k), '[]'::jsonb)));
end
$fn$;
revoke execute on function public.period_check_postings(uuid, uuid, date, date, text, datemultirange) from public, anon, authenticated;

-- ── the money of a provider ─────────────────────────────────────────────
-- Captured and not credited, by the words of reconcile_workspace, with what a person needs to find it at the provider.
-- The capture itself has no date of its own here: the payment counts for the period in which it was started.
create or replace function public.period_check_provider(p_workspace_id uuid, p_a timestamptz, p_b timestamptz)
returns jsonb language sql stable security definer set search_path = public as $fn$
  with missing as (
    select pi.* from public.payment_intents pi
     where pi.workspace_id = p_workspace_id and pi.status = 'captured' and pi.created_at >= p_a and pi.created_at < p_b
       and not exists (select 1 from public.ledger_entries l
                        where l.id = pi.ledger_entry_id and l.workspace_id = pi.workspace_id and l.member_id = pi.member_id and l.kind = 'credit'
                          and l.category = 'payment' and l.amount_cents = pi.amount_cents and l.period = pi.period)
  )
  select jsonb_build_object('state', case when count(*) = 0 then 'clean' else 'differences' end,
    'differences', coalesce(jsonb_agg(jsonb_build_object('reason', 'captured_not_credited', 'payment_id', m.id, 'customer_id', m.member_id, 'provider', m.provider,
      'reference', m.reference, 'currency', m.currency, 'amount_cents', m.amount_cents, 'started_at', m.created_at) order by m.created_at, m.id), '[]'::jsonb),
    'known', '[]'::jsonb)
    from missing m;
$fn$;
revoke execute on function public.period_check_provider(uuid, timestamptz, timestamptz) from public, anon, authenticated;

-- ── the checks of the business ──────────────────────────────────────────
-- reconcile_workspace looks at everything the business ever wrote. Of what it finds, this keeps what belongs to the
-- period: a document issued or paid in it, a ledger entry or an online payment of it.
create or replace function public.period_check_checks(p_workspace_id uuid, p_a timestamptz, p_b timestamptz)
returns jsonb language sql stable security definer set search_path = public as $fn$
  with found as (
    select r."check" as name, r.subject, r.detail, coalesce(m.invoice_id, p.invoice_id, i.id) as invoice_id,
           array[m.matched_at, p.matched_at, i.issued_at, le.created_at, pi.created_at] as moments
      from public.reconcile_workspace(p_workspace_id) r
      left join public.invoice_matches m on r."check" in ('match_credit_amount', 'match_crosses_workspaces') and m.id = r.subject
      left join public.invoice_match_payments p on r."check" = 'extra_payment_unbacked' and p.id = r.subject
      left join public.invoices i on r."check" = 'invoice_crosses_workspaces' and i.id = r.subject
      left join public.ledger_entries le on r."check" = 'ledger_crosses_workspaces' and le.id = r.subject
      left join public.payment_intents pi on r."check" = 'captured_payment_uncredited' and pi.id = r.subject
  ), mine as (
    -- a check this function does not know has no moment: it is kept, an unknown finding is no reason to say clean
    select f.*, i.number from found f left join public.invoices i on i.id = f.invoice_id
     where coalesce(array_remove(f.moments || i.issued_at, null), '{}') = '{}'
        or exists (select 1 from unnest(f.moments || i.issued_at) t where t >= p_a and t < p_b)
  )
  select jsonb_build_object('state', case when count(*) = 0 then 'clean' else 'differences' end,
    'differences', coalesce(jsonb_agg(jsonb_build_object('reason', m.name, 'subject', m.subject, 'detail', m.detail, 'document_id', m.invoice_id,
      'number', coalesce(m.number, '')) order by m.name, m.number, m.subject), '[]'::jsonb),
    'known', '[]'::jsonb)
    from mine m;
$fn$;
revoke execute on function public.period_check_checks(uuid, timestamptz, timestamptz) from public, anon, authenticated;

-- ── the exports ─────────────────────────────────────────────────────────
-- A document belongs in the files of the day it was issued and of each day money moved on it. It is a difference when no
-- file covering that day, and no transfer of the document, was made after its last change. A file says which days it
-- covers and not which issuer or documents it holds, so a file of another issuer counts too.
create or replace function public.period_check_exports(p_workspace_id uuid, p_issuer_site_id uuid, p_from date, p_to date, p_tz text, p_utc_days datemultirange)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_unassigned boolean := public.period_check_takes_unassigned(p_workspace_id, p_issuer_site_id);
begin
  -- a business that keeps neither periods nor transfers logs no export: whether one was made is not known
  if not (public.feature_effective(p_workspace_id, 'accountingPeriods') or public.feature_effective(p_workspace_id, 'accountingConnectors')) then
    return jsonb_build_object('state', 'unavailable', 'reason', 'exports_not_logged', 'code', 'exports_not_logged');
  end if;
  return (with docs as materialized (
    select i.id, i.number, i.issued_at, i.voided_at from public.invoices i
     where i.workspace_id = p_workspace_id and coalesce(i.kind, '') <> 'settlement' and i.total_cents <> 0
       and (i.site_id = p_issuer_site_id or (i.site_id is null and v_unassigned))
  ), facts (id, day, changed_at) as (
    select d.id, public.posting_day(d.issued_at, p_tz, p_utc_days), greatest(d.issued_at, d.voided_at) from docs d
    union all
    select d.id, public.posting_day(p.matched_at, p_tz, p_utc_days), greatest(p.matched_at, e.decided_at)
      from public.invoice_match_payments p join docs d on d.id = p.invoice_id left join public.events e on e.id = p.event_id
     where p.workspace_id = p_workspace_id and e.status is distinct from 'pending'
    union all
    -- the match: a payout of a credit note has no part of its own
    select d.id, public.posting_day(m.matched_at, p_tz, p_utc_days), m.matched_at
      from public.invoice_matches m join docs d on d.id = m.invoice_id where m.workspace_id = p_workspace_id and m.status = 'confirmed'
    union all
    select d.id, public.posting_day(m.writeoff_at, p_tz, p_utc_days), m.writeoff_at
      from public.invoice_matches m join docs d on d.id = m.invoice_id where m.workspace_id = p_workspace_id and m.writeoff_at is not null
    union all
    -- an undone payment leaves the day it was booked on: that day changed when it was undone
    select d.id, public.posting_day(u.matched_at, p_tz, p_utc_days), u.created_datetime
      from public.bank_line_unmatches u join docs d on d.id = u.invoice_id where u.workspace_id = p_workspace_id and u.matched_at is not null
    union all
    select d.id, public.posting_day(le.created_at, p_tz, p_utc_days), r.reversed_at
      from public.counter_payment_reversals r join docs d on d.id = r.invoice_id join public.ledger_entries le on le.id = r.payment_ledger_id
     where r.workspace_id = p_workspace_id
  ), files as materialized (
    select x.period_from, x.period_to, x.exported_at from public.book_exports x
     where x.workspace_id = p_workspace_id and x.period_from <= p_to and x.period_to >= p_from
  ), transfers as materialized (
    select t.document_id, coalesce(t.acknowledged_at, t.sent_at) as at from public.accounting_deliveries t
     where t.workspace_id = p_workspace_id and t.issuer_site_id = p_issuer_site_id and t.connection_id is not null
       and t.status in ('sent', 'acknowledged') and coalesce(t.acknowledged_at, t.sent_at) is not null
  ), judged as (
    select f.id, max(f.changed_at) as changed_at, max(c.at) as carried_at
      from facts f
      cross join lateral (
        select max(y.at) as at from (select x.exported_at as at from files x where f.day between x.period_from and x.period_to
                                     union all select t.at from transfers t where t.document_id = f.id) y) c
     where f.day between p_from and p_to and (c.at is null or c.at <= f.changed_at)
     group by 1
  ), open_docs as (
    -- a cancelled document that was in no file is in none: nothing is missing
    select d.*, j.changed_at, j.carried_at from judged j join docs d on d.id = j.id
     where d.voided_at is null or (j.carried_at is not null and j.carried_at > d.issued_at)
  )
  select jsonb_build_object('state', case when exists (select 1 from open_docs) then 'differences' else 'clean' end,
    'last_export_at', (select max(z.at) from (select x.exported_at as at from files x union all select t.at from transfers t) z),
    'differences', coalesce((select jsonb_agg(jsonb_build_object('reason', case when o.carried_at is null then 'never_exported' else 'changed_after_export' end,
        'document_id', o.id, 'number', o.number, 'changed_at', o.changed_at, 'exported_at', o.carried_at) order by o.issued_at, o.number) from open_docs o), '[]'::jsonb),
    'known', '[]'::jsonb));
end
$fn$;
revoke execute on function public.period_check_exports(uuid, uuid, date, date, text, datemultirange) from public, anon, authenticated;

-- ── the whole ───────────────────────────────────────────────────────────
-- Reads one period of one issuer. A section that cannot be read answers 'unavailable' with its reason and never looks
-- clean; the others still answer. The whole is clean only when all five are.
create or replace function public.period_check_v1(p_workspace_id uuid, p_issuer_site_id uuid, p_from date, p_to date)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_tz text;
  v_utc_days datemultirange;
  v_a timestamptz;
  v_b timestamptz;
  v_name text;
  v_section jsonb;
  v_sections jsonb := '{}'::jsonb;
  v_answer jsonb;
begin
  -- Who may ask and what for is settled here, outside the sections: nothing below turns a refusal into a reason.
  if auth.uid() is null then raise exception 'not signed in' using errcode = 'DKN01'; end if;
  if public.mcp_is_delegated() or not public.has_permission(p_workspace_id, 'viewFinances') then
    raise exception 'you may not read the books' using errcode = 'DKN01';
  end if;
  if p_from is null or p_to is null or p_to < p_from or p_to - p_from > 3660 then
    raise exception 'a period runs from a day to a later one, at most ten years on' using errcode = 'DKN02', detail = 'period';
  end if;
  if not exists (select 1 from public.sites s where s.id = p_issuer_site_id and s.workspace_id = p_workspace_id) then
    raise exception 'unknown issuer' using errcode = 'DKA03', detail = 'issuer_unknown';
  end if;
  -- The days are the business's own, from midnight to midnight there. The books of periods closed while they counted in
  -- UTC keep those days (posting_day); the receivables do not, as the customers' statements do not.
  select coalesce(nullif(w.timezone, ''), 'UTC') into v_tz from public.workspaces w where w.id = p_workspace_id;
  v_a := p_from::timestamp at time zone v_tz;
  v_b := (p_to + 1)::timestamp at time zone v_tz;
  select coalesce(range_agg(daterange(bp.period_from, bp.period_to, '[]')), '{}') into v_utc_days
    from public.book_periods bp where bp.workspace_id = p_workspace_id and bp.days_in_utc;

  foreach v_name in array array['receivables', 'postings', 'provider', 'checks', 'exports'] loop
    begin
      v_section := case v_name
        when 'receivables' then public.period_check_receivables(p_workspace_id, p_issuer_site_id, v_a, v_b)
        when 'postings' then public.period_check_postings(p_workspace_id, p_issuer_site_id, p_from, p_to, v_tz, v_utc_days)
        when 'provider' then public.period_check_provider(p_workspace_id, v_a, v_b)
        when 'checks' then public.period_check_checks(p_workspace_id, v_a, v_b)
        else public.period_check_exports(p_workspace_id, p_issuer_site_id, p_from, p_to, v_tz, v_utc_days) end;
    exception
      -- a refusal of access is the answer to the whole question, not the state of one section
      when insufficient_privilege or sqlstate 'DKN01' then raise;
      -- The failures of a reading, by their class: a rule of the business that refuses (DK), a function that raises, wrong
      -- data, a missing object, a limit. Anything else, as a statement stopped for its time or a lost connection, fails
      -- the whole check: that is no answer about one section.
      when sqlstate 'DK000' or plpgsql_error or data_exception or cardinality_violation or integrity_constraint_violation
        or syntax_error_or_access_rule_violation or feature_not_supported or program_limit_exceeded or insufficient_resources
        or internal_error then
      v_section := jsonb_build_object('state', 'unavailable', 'reason', sqlerrm, 'code', sqlstate);
    end;
    -- a section that answers nothing has not been read
    v_sections := v_sections || jsonb_build_object(v_name,
      coalesce(v_section, jsonb_build_object('state', 'unavailable', 'reason', 'no answer', 'code', '')));
  end loop;

  v_answer := jsonb_build_object('workspace_id', p_workspace_id, 'issuer_site_id', p_issuer_site_id, 'from', p_from, 'to', p_to, 'time_zone', v_tz,
    'state', case when exists (select 1 from jsonb_each(v_sections) s where s.value ->> 'state' = 'unavailable') then 'unavailable'
                  when exists (select 1 from jsonb_each(v_sections) s where s.value ->> 'state' is distinct from 'clean') then 'differences'
                  else 'clean' end) || v_sections;
  -- The digest is of everything but the moment of reading: the same figures have the same digest, so a later reading
  -- tells whether anything changed. The moment is the start of the transaction, never later than what was read.
  return v_answer || jsonb_build_object('digest', encode(sha256(convert_to(v_answer::text, 'UTF8')), 'hex'), 'read_at', now());
end
$fn$;
comment on function public.period_check_v1(uuid, uuid, date, date) is
  'Whether a period adds up before its figures go to the accountant: receivables, postings, provider money, checks and exports, each clean, with differences or unavailable. Reads only.';
revoke execute on function public.period_check_v1(uuid, uuid, date, date) from public, anon;
grant execute on function public.period_check_v1(uuid, uuid, date, date) to authenticated;

select public.set_deskilo_schema_version(1307);
