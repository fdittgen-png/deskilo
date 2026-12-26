-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.propose_counterpart_v1(p_workspace_id uuid, p_kind text, p_document_id uuid, p_revision integer, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_me uuid;
  v_partner uuid;
  v_customer uuid;
  v_quote public.customer_quotes;
  v_quote_rev public.customer_quote_revisions;
  v_sale public.customer_orders;
  v_sale_rev public.customer_order_revisions;
  v_purchase public.purchase_orders;
  v_pair record;
  v_terms jsonb;
  v_digest text;
  v_row public.interworkspace_orders;
  v_seller uuid;
  v_buyer uuid;
begin
  perform public.interworkspace_writer(p_workspace_id);
  if p_kind = 'quote' then
    v_me := (public.customer_quote_actor(p_workspace_id)).id;
    select q.subject_member_id into v_customer from public.customer_quotes q where q.id = p_document_id and q.workspace_id = p_workspace_id;
  elsif p_kind = 'sales_order' then
    v_me := (public.customer_order_actor(p_workspace_id)).id;
    select o.subject_member_id into v_customer from public.customer_orders o where o.id = p_document_id and o.workspace_id = p_workspace_id;
  elsif p_kind = 'purchase_order' then
    v_me := public.purchase_order_actor(p_workspace_id);
    select * into v_purchase from public.purchase_orders o where o.id = p_document_id and o.workspace_id = p_workspace_id;
  else
    raise exception 'unknown kind of document' using errcode = 'DKQ06', detail = 'kind';
  end if;
  if v_customer is null and v_purchase.id is null then raise exception 'unknown document' using errcode = 'DKQ01'; end if;
  perform public.require_feature(p_workspace_id, 'interWorkspaceOrders');
  if p_kind = 'quote' then perform public.require_feature(p_workspace_id, 'salesOrders'); end if;
  if p_request_id is null then raise exception 'a request id is required' using errcode = 'DKQ06', detail = 'request'; end if;

  -- the pair first, then the document's rows, then the document: accepting takes them in the same order. Of several businesses
  -- one customer or supplier is linked to, the one that is linked back.
  if p_kind = 'purchase_order' then
    select l.target_workspace_id into v_partner from public.party_links l
     where l.workspace_id = p_workspace_id and l.supplier_id = v_purchase.supplier_id and l.state = 'confirmed'
     order by exists (select 1 from public.billing_party_links b where b.workspace_id = l.target_workspace_id and b.target_workspace_id = l.workspace_id
                         and b.state = 'confirmed') desc, l.id limit 1;
    select * into v_pair from public.interworkspace_pair(v_partner, p_workspace_id, false, null, v_purchase.supplier_id);
    perform 1 from public.interworkspace_orders o where o.purchase_order_id = p_document_id order by o.id for update;
    select * into v_purchase from public.purchase_orders o where o.id = p_document_id for update;
    if v_purchase.state <> 'sent' or v_purchase.revision is distinct from p_revision then
      raise exception 'only a purchase order that was sent is proposed' using errcode = 'DKQ20', detail = 'stale';
    end if;
    v_terms := public.interworkspace_purchase_terms(v_purchase);
  else
    select l.target_workspace_id into v_partner from public.billing_party_links l
     where l.workspace_id = p_workspace_id and l.member_id = v_customer and l.state = 'confirmed'
     order by exists (select 1 from public.party_links b where b.workspace_id = l.target_workspace_id and b.target_workspace_id = l.workspace_id
                         and b.subject_kind = 'supplier' and b.state = 'confirmed') desc, l.id limit 1;
    select * into v_pair from public.interworkspace_pair(p_workspace_id, v_partner, p_kind = 'quote', v_customer);
    perform 1 from public.interworkspace_orders o where p_document_id = case p_kind when 'quote' then o.quote_id else o.sales_order_id end
     order by o.id for update;
    if p_kind = 'quote' then
      select * into v_quote from public.customer_quotes q where q.id = p_document_id for update;
      select * into v_quote_rev from public.customer_quote_revisions r
       where r.quote_id = v_quote.id and r.revision = p_revision and r.status = 'sent' and r.superseded_at is null;
      if v_quote.status <> 'sent' or v_quote_rev.id is null then
        raise exception 'only the current sent revision is proposed' using errcode = 'DKQ20', detail = 'stale';
      end if;
      v_terms := public.interworkspace_sales_terms(p_workspace_id, v_quote.reference, v_quote_rev.lines, v_quote_rev.frozen, v_quote_rev.issued_on,
        v_quote_rev.valid_until, public.document_day(v_quote_rev.header ->> 'requested_on'));
    else
      select * into v_sale from public.customer_orders o where o.id = p_document_id for update;
      select * into v_sale_rev from public.customer_order_revisions r
       where r.order_id = v_sale.id and r.revision = p_revision and r.status = 'confirmed' and r.superseded_at is null;
      if v_sale.status <> 'confirmed' or v_sale.order_type = 'return' or v_sale_rev.id is null then
        raise exception 'only the current confirmed revision is proposed' using errcode = 'DKQ20', detail = 'stale';
      end if;
      v_terms := public.interworkspace_sales_terms(p_workspace_id, v_sale.reference, v_sale_rev.lines, v_sale_rev.frozen, v_sale_rev.ordered_on,
        null, v_sale_rev.requested_on);
    end if;
  end if;
  if exists (select 1 from public.workspaces w where w.id = v_partner and w.currency_code is distinct from v_terms ->> 'currency') then
    raise exception 'the two businesses do not use the same currency' using errcode = 'DKQ19', detail = 'currency';
  end if;

  v_digest := encode(sha256(convert_to(v_terms::text, 'UTF8')), 'hex');
  v_seller := case when p_kind = 'purchase_order' then v_partner else p_workspace_id end;
  v_buyer := case when p_kind = 'purchase_order' then p_workspace_id else v_partner end;
  if exists (select 1 from public.interworkspace_orders o where o.state = 'linked'
                and p_document_id = case p_kind when 'quote' then o.quote_id when 'sales_order' then o.sales_order_id else o.purchase_order_id end) then
    raise exception 'the document already has its counterpart' using errcode = 'DKQ20', detail = 'answered';
  end if;
  -- the proposal to another business ends with what it read; this one is looked for by the document and the two businesses
  update public.interworkspace_orders o set state = 'ended'
   where o.state <> 'ended' and (o.workspace_id, o.buyer_workspace_id) is distinct from (v_seller, v_buyer)
     and p_document_id = case p_kind when 'quote' then o.quote_id when 'sales_order' then o.sales_order_id else o.purchase_order_id end;
  select * into v_row from public.interworkspace_orders o
   where o.workspace_id = v_seller and o.buyer_workspace_id = v_buyer
     and p_document_id = case p_kind when 'quote' then o.quote_id when 'sales_order' then o.sales_order_id else o.purchase_order_id end for update;
  if v_row.id is null then
    insert into public.interworkspace_orders (workspace_id, buyer_workspace_id, billing_link_id, party_link_id, origin, quote_id, sales_order_id,
      purchase_order_id, document_revision, payload, digest, proposed_by, proposed_request_id)
    values (v_seller, v_buyer, v_pair.billing_link_id, v_pair.party_link_id, p_kind,
      v_quote.id, v_sale.id, v_purchase.id, p_revision, v_terms, v_digest, v_me, p_request_id)
    returning * into v_row;
  elsif v_row.state <> 'proposed' or v_row.document_revision <> p_revision or v_row.digest <> v_digest
        or v_row.billing_link_id <> v_pair.billing_link_id or v_row.party_link_id <> v_pair.party_link_id then
    update public.interworkspace_orders o set
      history = o.history || jsonb_build_array(jsonb_build_object('version', o.version, 'revision', o.document_revision, 'payload', o.payload,
        'digest', o.digest, 'proposed_at', o.proposed_at, 'reason', o.reason)),
      version = o.version + 1, document_revision = p_revision, payload = v_terms, digest = v_digest, state = 'proposed', reason = '',
      billing_link_id = v_pair.billing_link_id, party_link_id = v_pair.party_link_id, proposed_by = v_me, proposed_at = now(),
      proposed_request_id = p_request_id, answered_by = null, answered_at = null, answered_request_id = null
     where o.id = v_row.id returning * into v_row;
  end if;
  return jsonb_build_object('id', v_row.id, 'state', v_row.state, 'version', v_row.version);
end;
$function$
