-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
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
           ('credit', 'received'), ('credit', 'credited'), ('credit', 'applied'), ('credit', 'freed'), ('credit', 'moved'), ('credit', 'reversed'), ('credit', 'deducted'), ('credit', 'refunded')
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
$function$
