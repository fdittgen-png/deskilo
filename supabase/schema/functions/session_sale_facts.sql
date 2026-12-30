-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_sale_facts(p_workspace_id uuid, p_from timestamp with time zone, p_to timestamp with time zone)
 RETURNS TABLE(measure text, ref uuid, at timestamp with time zone, kind text, amount_minor bigint, currency text, session_ids uuid[], number text, open boolean, sale uuid, own boolean)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with documents as materialized (
    -- each with the invoice of its sale and the document it is a part of; a part of a document is money
    select 'invoiced' as measure, i.id as ref, i.id as document, coalesce(i.credit_of_invoice_id, i.id) as invoice_id, i.issued_at as at, null::numeric as part
      from public.invoices i
     where i.workspace_id = p_workspace_id and i.issued_at >= p_from and i.issued_at < p_to and i.voided_at is null
    union all
    select 'received', mp.id, mp.invoice_id, mp.invoice_id, mp.matched_at, mp.amount_cents
      from public.invoice_match_payments mp
      join public.invoices i on i.workspace_id = mp.workspace_id and i.id = mp.invoice_id and i.credit_of_invoice_id is null
     where mp.workspace_id = p_workspace_id and mp.matched_at >= p_from and mp.matched_at < p_to
    union all
    -- a payment of an invoice that gathers others belongs to those, each by its amount
    select 'received', mp.id, g.id, coalesce(g.credit_of_invoice_id, g.id), mp.matched_at, mp.amount_cents::numeric * g.total_cents / s.total_cents
      from public.invoice_match_payments mp
      join public.invoices s on s.workspace_id = mp.workspace_id and s.id = mp.invoice_id and s.kind = 'settlement' and s.total_cents <> 0
      join public.invoices g on g.workspace_id = s.workspace_id and g.settled_by_invoice_id = s.id
     where mp.workspace_id = p_workspace_id and mp.matched_at >= p_from and mp.matched_at < p_to
    union all
    -- money paid back on a credit note; what is kept for the next invoice was not paid back
    select 'received', r.id, c.id, c.credit_of_invoice_id, r.paid_at, -r.amount_cents
      from public.credit_note_refunds r
      join public.invoices c on c.workspace_id = r.workspace_id and c.id = r.invoice_id and c.credit_of_invoice_id is not null and c.voided_at is null
     where r.workspace_id = p_workspace_id and r.status = 'confirmed' and r.way is distinct from 'credit' and r.paid_at >= p_from and r.paid_at < p_to
  ), sold as materialized (
    -- the sales these are of: a pass by its line, an invoice for places whole
    select e.source_invoice_id as invoice_id, e.id as sale, e.source_line_id::text as line_id,
           case when e.product ->> 'sessions' is null then 'membership' else 'pass' end as kind,
           -- a pass for one session, bought for one place, is a sale of that class
           case when pp.session_id is not null then array[pp.session_id] end as session_ids
      from public.session_entitlements e
      left join public.session_place_purchases pp on pp.entitlement_id = e.id and e.product ->> 'sessions' = '1'
     where e.workspace_id = p_workspace_id and e.source_kind = 'sale' and e.source_invoice_id in (select d.invoice_id from documents d)
    union all
    -- the class it was sold for, wherever the place was moved to afterwards
    select a.invoice_id, a.invoice_id, null, min(a.source), array_agg(distinct a.session_id)
      from public.session_sale_allocations a
     where a.workspace_id = p_workspace_id and a.entitlement_id is null and a.kind = 'use' and a.invoice_id in (select d.invoice_id from documents d)
     group by a.invoice_id
  ), lined as materialized (
    select s.*, i.total_cents::numeric as total, upper(i.currency) as currency,
           case when s.line_id is null then i.total_cents::bigint
                else (select public.session_sale_minor(l #>> '{commercial,amounts,gross_minor}') from jsonb_array_elements(i.lines) l
                       where l #>> '{commercial,line_id}' = s.line_id limit 1) end as line_minor
      from sold s join public.invoices i on i.workspace_id = p_workspace_id and i.id = s.invoice_id and i.voided_at is null
  ), written as (
    select d.measure, d.ref, d.at, l.kind, l.currency, l.session_ids, x.number, l.sale, d.part, x.id = l.invoice_id as own, x.total_cents::numeric as total,
           case when x.id = l.invoice_id then l.line_minor
                when l.line_id is not null and jsonb_path_exists(x.lines, '$[*].commercial.credits_line_id')
                  then (select coalesce(sum(public.session_sale_minor(c #>> '{commercial,amounts,gross_minor}')), 0)::bigint from jsonb_array_elements(x.lines) c
                         where c #>> '{commercial,credits_line_id}' = l.line_id)
                else round(x.total_cents::numeric * l.line_minor / nullif(l.total, 0))::bigint end as minor
      from documents d join lined l on l.invoice_id = d.invoice_id join public.invoices x on x.workspace_id = p_workspace_id and x.id = d.document
  )
  select w.measure, w.ref, w.at, w.kind, case when w.part is null then w.minor else round(w.part * w.minor / nullif(w.total, 0))::bigint end,
         w.currency, w.session_ids, w.number, w.part is null and w.own and w.minor is null, w.sale, w.own
    from written w
  union all
  -- the counter's sale and its corrections, line by line; it is paid where it is sold
  select m.measure, l.id, r.finalized_at, h.kind, case when r.kind = 'correction' then -l.gross_minor else l.gross_minor end, upper(r.currency),
         null, r.number, false, coalesce(l.corrects_line_id, l.id), r.kind <> 'correction'
    from public.counter_receipts r
    join public.counter_receipt_lines l on l.workspace_id = r.workspace_id and l.receipt_id = r.id
    join lateral (select case when e.product ->> 'sessions' is null then 'membership' else 'pass' end as kind from public.session_entitlements e
                   where e.workspace_id = r.workspace_id and e.source_kind = 'counter' and e.source_line_id = coalesce(l.corrects_line_id, l.id) limit 1) h on true
    cross join unnest(array['invoiced', 'received']) m(measure)
   where r.workspace_id = p_workspace_id and r.state = 'finalized' and r.finalized_at >= p_from and r.finalized_at < p_to
  union all
  -- the worth counts on the day of the class, a counter-row never before it was written
  select 'value', v.id, v.at, v.source, v.amount_minor, v.currency, array[v.session_id], null, v.basis = 'open', null, null
    from (select a.*, s.starts_at as at, s.state, s.ends_at from public.sessions s
            join public.session_sale_allocations a on a.workspace_id = s.workspace_id and a.session_id = s.id
           where s.workspace_id = p_workspace_id and s.starts_at >= p_from and s.starts_at < p_to and (a.kind = 'use' or a.written_at <= s.starts_at)
          union all
          select a.*, a.written_at, s.state, s.ends_at from public.session_sale_allocations a
            join public.sessions s on s.workspace_id = a.workspace_id and s.id = a.session_id
           where a.workspace_id = p_workspace_id and a.kind <> 'use' and a.written_at >= p_from and a.written_at < p_to and s.starts_at < a.written_at) v
   where v.state = 'completed' or (v.state = 'scheduled' and v.ends_at <= public.business_now(p_workspace_id))
$function$
