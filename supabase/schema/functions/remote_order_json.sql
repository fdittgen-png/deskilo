-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.remote_order_json(o remote_orders)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select jsonb_strip_nulls(jsonb_build_object('id', o.id, 'link_id', o.link_id, 'order_ref', o.order_ref, 'side', o.side, 'state', o.state, 'reason', o.reason,
    'purchase_order_id', o.purchase_order_id, 'sales_order_id', o.sales_order_id, 'party_id', coalesce(l.supplier_id, l.member_id), 'name', l.peer_name, 'link_state', l.state, 'moved_to', l.moved_to,
    'fingerprint', o.fingerprint, 'terms', o.terms, 'lines', case o.side when 'seller' then o.lines end, 'answer', o.answer,
    'sent_at', coalesce(o.happened_at, o.created_datetime), 'acted_by', o.acted_by, 'acted_at', o.acted_at, 'seen_at', o.seen_at))
    from public.remote_business_links l where l.link_id = o.link_id
$function$
