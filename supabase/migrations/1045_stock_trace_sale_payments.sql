-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (stock_trace_step restated whole from its live definition; its answer gains keys on an invoice document)
--
-- #4173 (G6, leaf 1) -- a sold goods line traces through its invoice to the money paid for it. The chain of a lot, a
-- piece or a sold line (stock_trace_chain_v1, stock_trace_find_v1) names each step's document; an invoice now also says
-- what was paid of it, as recorded: each payment matched to it (its amount, the day it was paid, `received`, or
-- `reversed` when the provider took it back), the first 20 by date with `payments_truncated` beyond, and what it still
-- owes (`still_due_cents`, in its `currency`). Nothing is inferred from names, dates or amounts: a payment is listed
-- only when it is matched to that invoice. As before, a reader without viewFinances is told an invoice exists and
-- nothing else; the payments ride on the same check. The step stays internal: revoked from every role, as 0923 did.

-- restates 0923 (stock_trace_step)
CREATE OR REPLACE FUNCTION public.stock_trace_step(p_workspace_id uuid, m stock_movements)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_strip_nulls(jsonb_build_object(
    'movement_id', m.id,
    'at', m.occurred_at,
    'reason', m.reason,
    'item_id', m.item_id,
    'variant_id', m.variant_id,
    'lot_id', m.lot_id,
    'quantity', m.quantity,
    'entered', case when m.entered_unit is not null then jsonb_build_object('unit', m.entered_unit, 'quantity', m.entered_quantity) end,
    'from', (select jsonb_build_object('id', z.id, 'code', z.code, 'kind', z.kind) from public.stock_locations z where z.id = m.from_location_id),
    'to', (select jsonb_build_object('id', z.id, 'code', z.code, 'kind', z.kind) from public.stock_locations z where z.id = m.to_location_id),
    'pieces', case when public.feature_effective(p_workspace_id, 'stockTags')
                   then (select count(*) from public.stock_movement_units l where l.movement_id = m.id) end,
    -- a document is named only to whom may read it (as stock_trace_purchase, 0865); otherwise its kind alone
    'document', coalesce(
      case when m.receipt_line_id is not null and not public.stock_trace_may(p_workspace_id, 'order')
           then jsonb_build_object('kind', 'delivery', 'state', 'unavailable') end,
      case when (m.counter_receipt_id is not null or m.invoice_id is not null) and not public.has_permission(p_workspace_id, 'viewFinances')
           then jsonb_build_object('kind', case when m.counter_receipt_id is not null then 'counter_receipt' else 'invoice' end, 'state', 'unavailable') end,
      (select jsonb_build_object('kind', 'delivery', 'id', r.id, 'order_id', o.id,
                                 'label', coalesce(nullif(o.reference, ''), o.year || '-' || lpad(o.number::text, 4, '0')),
                                 'supplier', s.name, 'received_on', r.received_on)
         from public.purchase_order_receipt_lines rl
         join public.purchase_order_receipts r on r.id = rl.receipt_id
         join public.purchase_orders o on o.id = r.order_id
         left join public.suppliers s on s.id = o.supplier_id
        where rl.id = m.receipt_line_id and rl.workspace_id = p_workspace_id),
      (select jsonb_build_object('kind', 'counter_receipt', 'id', c.id, 'label', c.number, 'line_id', m.counter_line_id)
         from public.counter_receipts c where c.id = m.counter_receipt_id and c.workspace_id = p_workspace_id),
      -- #4173: an invoice names what was paid of it, as recorded (each payment matched to it, received or reversed, the
      -- first 20 by date) and what it still owes; the reader already holds viewFinances here
      (select jsonb_build_object('kind', 'invoice', 'id', i.id, 'label', i.number, 'currency', i.currency,
                                 'still_due_cents', public.invoice_still_due_cents(i.id),
                                 'payments', coalesce((
                                   select jsonb_agg(p.j order by p.rn) from (
                                     select row_number() over (order by mp.matched_at, mp.id) as rn,
                                            jsonb_build_object('amount_cents', mp.amount_cents, 'paid_on', l.occurred_on,
                                              'state', case when exists (select 1 from public.payment_intents pi
                                                                          where pi.ledger_entry_id = l.id and pi.status = 'reversed')
                                                            then 'reversed' else 'received' end) as j
                                       from public.invoice_match_payments mp
                                       join public.ledger_entries l on l.id = mp.payment_ledger_id
                                      where mp.invoice_id = i.id and mp.workspace_id = p_workspace_id) p
                                    where p.rn <= 20), '[]'::jsonb),
                                 'payments_truncated', (select count(*) > 20 from public.invoice_match_payments mp
                                                         where mp.invoice_id = i.id and mp.workspace_id = p_workspace_id))
         from public.invoices i where i.id = m.invoice_id and i.workspace_id = p_workspace_id),
      case when m.event_id is not null then jsonb_build_object('kind', 'event', 'id', m.event_id) end)
  ));
$function$;

revoke execute on function public.stock_trace_step(uuid, public.stock_movements) from public, anon, authenticated;

select public.set_deskilo_schema_version(1045);
