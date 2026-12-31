-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.interworkspace_accept(p_row interworkspace_orders, p_me uuid, p_version integer, p_request_id uuid, p_automatic boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_mine uuid := case p_row.origin when 'purchase_order' then p_row.workspace_id else p_row.buyer_workspace_id end;
  v_kind text := case p_row.origin when 'purchase_order' then 'sales_order' else 'purchase_order' end;
  v_pair record;
  v_made uuid;
begin
  if p_row.state in ('linked', 'refused') then raise exception 'the proposal was answered' using errcode = 'DKQ20', detail = 'answered'; end if;
  if not public.interworkspace_stands(p_row) then
    raise exception 'the link of the proposal has ended' using errcode = 'DKQ22', detail = 'no_link';
  end if;
  -- the customer and the supplier are those of the row's own two links, never of another link of the same businesses
  select * into v_pair from public.interworkspace_pair(p_row.workspace_id, p_row.buyer_workspace_id, p_row.origin = 'quote',
    (select l.member_id from public.billing_party_links l where l.id = p_row.billing_link_id),
    (select l.supplier_id from public.party_links l where l.id = p_row.party_link_id));
  if v_pair.billing_link_id <> p_row.billing_link_id or v_pair.party_link_id <> p_row.party_link_id then
    raise exception 'the link of the proposal has ended' using errcode = 'DKQ22', detail = 'no_link';
  end if;
  -- the document itself is held before it is judged, so that a revision or a cancellation comes before this or after it
  if p_row.origin = 'quote' then perform 1 from public.customer_quotes q where q.id = p_row.quote_id for update;
  elsif p_row.origin = 'sales_order' then perform 1 from public.customer_orders o where o.id = p_row.sales_order_id for update;
  else perform 1 from public.purchase_orders o where o.id = p_row.purchase_order_id for update; end if;
  if p_row.version is distinct from p_version or not public.interworkspace_current(p_row) then
    raise exception 'the proposal changed since it was read' using errcode = 'DKQ20', detail = 'stale';
  end if;
  if exists (select 1 from public.workspaces w where w.id = v_mine and w.currency_code is distinct from p_row.payload ->> 'currency') then
    raise exception 'the two businesses do not use the same currency' using errcode = 'DKQ19', detail = 'currency';
  end if;

  if v_kind = 'sales_order' then
    v_made := (public.interworkspace_make_sales_order_core(v_mine, p_me, v_pair.member_id, p_row.payload, p_request_id) ->> 'order_id')::uuid;
  else
    if p_row.origin = 'quote' then
      perform public.customer_quote_decide(p_row.workspace_id, p_row.quote_id, p_row.document_revision, 'accepted',
        public.workspace_today(p_row.workspace_id), 'linked_business', '', null);
    end if;
    v_made := (public.interworkspace_make_purchase_order_core(v_mine, p_me, v_pair.supplier_id, p_row.payload, p_row.items, p_request_id) ->> 'id')::uuid;
    if p_row.origin = 'quote' then
      update public.purchase_orders set state = 'sent', sent_at = public.business_now(p_row.buyer_workspace_id), sent_via = 'linked', revision = revision + 1 where id = v_made;
    end if;
    -- a buyer without the seller's rate has the price before VAT a piece, as long as its lines come to the same amount but for a cent
    if coalesce((select sum((public.purchase_order_line_amounts(l, l.quantity)).net) from public.purchase_order_lines l where l.order_id = v_made)
         not in ((p_row.payload ->> 'net_cents')::numeric, (select sum(public.interworkspace_line_net(case when public.interworkspace_buyer_rate(v_mine, null, e) is null then e - 'price_with_vat' else e end))
                   from jsonb_array_elements(p_row.payload -> 'lines') e)), true)
       or exists (select 1 from jsonb_array_elements(p_row.payload -> 'lines') e where public.interworkspace_buyer_rate(v_mine, null, e) is null and not public.interworkspace_same_price(e, e - 'price_with_vat')) then
      raise exception 'the order does not give the total of the terms' using errcode = 'DKQ19', detail = 'document';
    end if;
  end if;
  update public.interworkspace_orders set state = 'linked', answered_by = p_me, answered_at = public.business_now(p_row.buyer_workspace_id), answered_request_id = p_request_id, automatic = p_automatic,
    sales_order_id = case v_kind when 'sales_order' then v_made else sales_order_id end,
    purchase_order_id = case v_kind when 'purchase_order' then v_made else purchase_order_id end,
    line_matches = public.interworkspace_match_places(p_row.payload, case v_kind when 'purchase_order' then v_made else p_row.purchase_order_id end)
   where id = p_row.id;
  return jsonb_build_object('id', p_row.id, 'state', 'linked', 'version', p_row.version, 'kind', v_kind, 'document_id', v_made);
end;
$function$
