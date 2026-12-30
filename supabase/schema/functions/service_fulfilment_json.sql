-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.service_fulfilment_json(f service_fulfilments)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object(
    'fulfilment_id', f.id, 'subject_id', f.subject_member_id,
    'state', f.state, 'revision', f.revision,
    'source', jsonb_build_object('kind', f.source_kind, 'id', f.source_id,
                                 'revision', f.source_revision, 'line_id', f.source_line_id),
    'item_id', f.item_id, 'variant_id', f.variant_id, 'scope', f.scope,
    'history', coalesce((select jsonb_agg(jsonb_build_object(
        'revision', t.revision, 'from', t.from_state, 'to', t.to_state, 'reason', t.reason,
        'actor_id', t.actor_member_id, 'at', t.occurred_at) order by t.revision)
      from public.service_fulfilment_transitions t where t.fulfilment_id = f.id), '[]'::jsonb),
    'quote', (select jsonb_build_object('quote_id', q.id, 'reference', q.reference, 'status', q.status)
      from public.customer_quotes q where f.source_kind = 'quote' and q.id = f.source_id),
    'invoices', coalesce((select jsonb_agg(jsonb_build_object(
        'invoice_id', i.id, 'number', i.number, 'total_cents', i.total_cents, 'currency', i.currency,
        'paid_cents', case when i.settled_by_invoice_id is not null then (select a.cents from public.invoice_paid_answer(i.id) a)
                           else coalesce((select m.paid_cents from public.invoice_matches m
                                 where m.invoice_id = i.id order by m.matched_at desc limit 1), 0) end,
        'corrections', coalesce((select jsonb_agg(jsonb_build_object(
            'invoice_id', c.id, 'number', c.number, 'total_cents', c.total_cents) order by c.issued_at)
          from public.invoices c where c.replaces_invoice_id = i.id), '[]'::jsonb))
        order by i.issued_at)
      from public.invoices i
      where i.id in (select public.service_fulfilment_invoice_ids(f))), '[]'::jsonb));
$function$
