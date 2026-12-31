-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.purchase_order_json(p_order uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object(
    'id', o.id, 'reference', o.reference, 'year', o.year, 'number', o.number, 'document_number', o.document_number,
    'supplier_id', o.supplier_id, 'supplier_name', s.name, 'state', o.state,
    'currency', o.currency, 'expected_on', o.expected_on, 'seller_ships_on', o.seller_ships_on, 'note', o.note,
    'recipient_email', o.recipient_email, 'revision', o.revision,
    'sent_at', o.sent_at, 'sent_via', o.sent_via, 'cancelled_at', o.cancelled_at,
    'cancel_reason', o.cancel_reason,
    'closed_at', o.closed_at, 'close_reason', o.close_reason, 'created_at', coalesce(o.happened_at, o.created_datetime),
    'accepted_cents', public.purchase_order_expected_cents(o.id),
    'lines', coalesce((select jsonb_agg(jsonb_build_object(
               'line_no', l.line_no, 'service_id', l.service_id, 'variant_id', l.variant_id, 'variant', public.stock_variant_label(l.variant_id), 'description', l.description,
               'quantity', l.quantity, 'unit', l.unit, 'unit_price_cents', l.unit_price_cents, 'price_gross', l.price_gross,
               'net_cents', (public.purchase_order_line_amounts(l, l.quantity)).net, 'gross_cents', (public.purchase_order_line_amounts(l, l.quantity)).gross,
               'vat_rate_percent', l.vat_rate_percent, 'received_quantity', l.received_quantity,
               'rejected_quantity', l.rejected_quantity, 'replaced_quantity', l.replaced_quantity, 'seller_ships_on', l.seller_ships_on,
               -- the name of the variant goes with the order: nothing is left to say in the text
               'several_codes', l.variant_id is null and public.purchase_line_says_no_code(o, l.service_id))
             order by l.line_no) from public.purchase_order_lines l where l.order_id = o.id), '[]'::jsonb),
    'project_id', o.project_id)
    -- the name of the project only for who reads the project book
    || coalesce((select jsonb_build_object('project_title', (select p.title from public.freelance_projects p
                                                              where p.workspace_id = o.workspace_id and p.id = o.project_id))
                   from public.members m
                  where m.workspace_id = o.workspace_id and m.user_id = auth.uid() and public.project_book_readable_by(m.id)), '{}'::jsonb)
    from public.purchase_orders o join public.suppliers s on s.id = o.supplier_id
   where o.id = p_order;
$function$
