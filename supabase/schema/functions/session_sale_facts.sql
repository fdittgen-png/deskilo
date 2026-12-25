-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_sale_facts(p_workspace_id uuid, p_from timestamp with time zone, p_to timestamp with time zone)
 RETURNS TABLE(measure text, ref uuid, at timestamp with time zone, kind text, amount_minor bigint, currency text, session_ids uuid[], number text, open boolean)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with sold as materialized (
    -- the sales by invoice: a pass by its line, an invoice for places whole
    select e.source_invoice_id as invoice_id, e.id as entitlement_id,
           case when e.product ->> 'sessions' is null then 'membership' else 'pass' end as kind,
           -- a pass for one session, bought for one place, is a sale of that class
           (select array[pp.session_id] from public.session_place_purchases pp
             where pp.entitlement_id = e.id and e.product ->> 'sessions' = '1') as session_ids
      from public.session_entitlements e
     where e.workspace_id = p_workspace_id and e.source_kind = 'sale'
    union all
    select a.invoice_id, null, min(a.source), array_agg(distinct a.session_id)
      from public.session_sale_allocations a where a.workspace_id = p_workspace_id and a.source <> 'pass' group by a.invoice_id
  ), lined as materialized (
    select s.*, i.issued_at, i.number, i.total_cents::bigint as total, upper(i.currency) as currency, st.line_minor, e.source_line_id::text as line_id
      from sold s join public.invoices i on i.workspace_id = p_workspace_id and i.id = s.invoice_id and i.voided_at is null
      left join public.session_entitlements e on e.id = s.entitlement_id
      cross join lateral public.session_sale_state(p_workspace_id, s.entitlement_id, s.invoice_id) st
  ), counter as (
    -- the counter's sale and its corrections, line by line; it is paid where it is sold
    select l.id, r.finalized_at as at, r.number, upper(r.currency) as currency,
           case when r.kind = 'correction' then -l.gross_minor else l.gross_minor end as minor, h.kind
      from (select distinct e.source_line_id as line_id, case when e.product ->> 'sessions' is null then 'membership' else 'pass' end as kind
              from public.session_entitlements e where e.workspace_id = p_workspace_id and e.source_kind = 'counter') h
      join public.counter_receipt_lines l on l.workspace_id = p_workspace_id and h.line_id in (l.id, l.corrects_line_id)
      join public.counter_receipts r on r.workspace_id = l.workspace_id and r.id = l.receipt_id and r.state = 'finalized'
  )
  select x.measure, x.ref, x.at, x.kind, x.minor, x.currency, x.session_ids, x.number, x.open from (
    select 'invoiced' as measure, l.invoice_id as ref, l.issued_at as at, l.kind, l.line_minor as minor, l.currency, l.session_ids, l.number, l.line_minor is null as open
      from lined l
    union all
    select 'invoiced', c.id, c.issued_at, l.kind,
           case when l.line_id is not null and jsonb_path_exists(c.lines, '$[*].commercial.credits_line_id')
             then (select coalesce(sum(public.session_sale_minor(cl #>> '{commercial,amounts,gross_minor}')), 0) from jsonb_array_elements(c.lines) cl
                    where cl #>> '{commercial,credits_line_id}' = l.line_id)
             else round(c.total_cents::numeric * l.line_minor / nullif(l.total, 0)) end::bigint,
           l.currency, l.session_ids, c.number, false
      from lined l join public.invoices c on c.workspace_id = p_workspace_id and c.credit_of_invoice_id = l.invoice_id and c.voided_at is null
    union all
    select 'received', mp.id, mp.matched_at, l.kind, round(mp.amount_cents::numeric * l.line_minor / nullif(l.total, 0))::bigint,
           l.currency, l.session_ids, l.number, false
      from lined l join public.invoice_match_payments mp on mp.workspace_id = p_workspace_id and mp.invoice_id = l.invoice_id
    union all
    select m.measure, c.id, c.at, c.kind, c.minor, c.currency, null, c.number, false
      from counter c cross join unnest(array['invoiced', 'received']) m(measure)
    union all
    -- the worth counts on the day of the class, a counter-row never before it was written
    select 'value', a.id, case when a.kind = 'use' then s.starts_at else greatest(s.starts_at, a.written_at) end, a.source, a.amount_minor,
           a.currency, array[a.session_id], null, a.basis = 'open'
      from public.session_sale_allocations a join public.sessions s on s.workspace_id = a.workspace_id and s.id = a.session_id
     where a.workspace_id = p_workspace_id and (s.state = 'completed' or (s.state = 'scheduled' and s.ends_at <= now()))
  ) x where x.at >= p_from and x.at < p_to
$function$
