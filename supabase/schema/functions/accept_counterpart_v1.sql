-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.accept_counterpart_v1(p_workspace_id uuid, p_id uuid, p_version integer, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_got record;
  v_row public.interworkspace_orders;
  v_pair record;
  v_made uuid;
  v_kind text;
begin
  if auth.uid() is null then raise exception 'a proposal is answered by whoever writes such orders' using errcode = 'DKN01'; end if;
  if public.mcp_is_delegated() then
    raise exception 'a proposal is answered in the app by whoever writes such orders' using errcode = 'DKN01';
  end if;
  v_got := public.interworkspace_received(p_workspace_id, p_id);
  v_row := v_got.found_order;
  v_kind := case when v_row.origin = 'purchase_order' then 'sales_order' else 'purchase_order' end;
  if p_request_id is null then raise exception 'a request id is required' using errcode = 'DKQ06', detail = 'request'; end if;
  if v_row.state = 'linked' and v_row.version = p_version then
    return jsonb_build_object('id', v_row.id, 'state', 'linked', 'version', v_row.version, 'kind', v_kind,
      'document_id', case v_kind when 'sales_order' then v_row.sales_order_id else v_row.purchase_order_id end);
  end if;
  perform public.require_feature(p_workspace_id, 'interWorkspaceOrders');
  if v_row.state in ('linked', 'refused') then raise exception 'the proposal was answered' using errcode = 'DKQ20', detail = 'answered'; end if;
  if not public.interworkspace_stands(v_row) then
    raise exception 'the link of the proposal has ended' using errcode = 'DKQ22', detail = 'no_link';
  end if;
  -- the customer and the supplier are those of the row's own two links, never of another link of the same businesses
  select * into v_pair from public.interworkspace_pair(v_row.workspace_id, v_row.buyer_workspace_id, v_row.origin = 'quote',
    (select l.member_id from public.billing_party_links l where l.id = v_row.billing_link_id),
    (select l.supplier_id from public.party_links l where l.id = v_row.party_link_id));
  if v_pair.billing_link_id <> v_row.billing_link_id or v_pair.party_link_id <> v_row.party_link_id then
    raise exception 'the link of the proposal has ended' using errcode = 'DKQ22', detail = 'no_link';
  end if;
  -- the document itself is held before it is judged, so that a revision or a cancellation comes before this or after it
  if v_row.origin = 'quote' then perform 1 from public.customer_quotes q where q.id = v_row.quote_id for update;
  elsif v_row.origin = 'sales_order' then perform 1 from public.customer_orders o where o.id = v_row.sales_order_id for update;
  else perform 1 from public.purchase_orders o where o.id = v_row.purchase_order_id for update; end if;
  if v_row.version is distinct from p_version or not public.interworkspace_current(v_row) then
    raise exception 'the proposal changed since it was read' using errcode = 'DKQ20', detail = 'stale';
  end if;
  if exists (select 1 from public.workspaces w where w.id = p_workspace_id and w.currency_code is distinct from v_row.payload ->> 'currency') then
    raise exception 'the two businesses do not use the same currency' using errcode = 'DKQ19', detail = 'currency';
  end if;

  if v_kind = 'sales_order' then
    v_made := (public.interworkspace_make_sales_order(p_workspace_id, v_pair.member_id, v_row.payload, p_request_id) ->> 'order_id')::uuid;
  else
    if v_row.origin = 'quote' then
      perform public.customer_quote_decide(v_row.workspace_id, v_row.quote_id, v_row.document_revision, 'accepted',
        public.workspace_today(v_row.workspace_id), 'linked_business', '', null);
    end if;
    v_made := (public.interworkspace_make_purchase_order(p_workspace_id, v_pair.supplier_id, v_row.payload, v_row.items, p_request_id) ->> 'id')::uuid;
    if v_row.origin = 'quote' then
      update public.purchase_orders set state = 'sent', sent_at = now(), sent_via = 'linked', revision = revision + 1 where id = v_made;
    end if;
    if (select sum(round(l.quantity * l.unit_price_cents)) from public.purchase_order_lines l where l.order_id = v_made)
       is distinct from (v_row.payload ->> 'net_cents')::numeric then
      raise exception 'the order does not give the total of the terms' using errcode = 'DKQ19', detail = 'document';
    end if;
  end if;
  update public.interworkspace_orders set state = 'linked', answered_by = v_got.me, answered_at = now(), answered_request_id = p_request_id,
    sales_order_id = case v_kind when 'sales_order' then v_made else sales_order_id end,
    purchase_order_id = case v_kind when 'purchase_order' then v_made else purchase_order_id end,
    line_matches = public.interworkspace_match_places(v_row.payload, case v_kind when 'purchase_order' then v_made else v_row.purchase_order_id end)
   where id = v_row.id;
  return jsonb_build_object('id', v_row.id, 'state', 'linked', 'version', v_row.version, 'kind', v_kind, 'document_id', v_made);
end;
$function$
