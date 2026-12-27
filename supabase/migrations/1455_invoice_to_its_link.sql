-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one more parameter with a default, two more columns in an answer, one new function; an app of the last release sends the two
-- parameters it knows, and is told that an invoice is not delivered where a business has to be chosen)
--
-- An invoice goes to the business it was made out to.
--
--   * deliver_linked_invoice_v1 takes the business the invoice goes to. A customer linked with one business needs none named; with
--     more than one and none named the answer is reason 'choose', and nothing goes.
--   * The first delivery decides for an invoice and all its credit notes. Another business named later gets reason 'other_business'
--     with the name of the first; where the link with the first has ended, the reason is 'no_link' and ended_with names it.
--   * A live business and a test business exchange nothing, in neither direction: reason 'copy'. businesses_share_environment
--     answers it, for invoices here and for quotes and orders in interworkspace_pair.
--   * invoice_link_deliveries_v1 names the business each invoice went to, and says the day of its first delivery.
--
-- Rows that change: invoice_link_deliveries gets the column target_workspace_id, filled for every delivery kept so far from the
-- link it went by. No other row is touched: an invoice that was delivered to two businesses keeps both deliveries, and the
-- first of them decides. Where that link is not kept any more the column stays empty, and what belongs to the invoice goes nowhere.

-- audience: all row readers, which are no app role here; invoice_link_deliveries_v1 answers whoever issues invoices
alter table public.invoice_link_deliveries add column target_workspace_id uuid;
comment on column public.invoice_link_deliveries.target_workspace_id is
  'The business it was delivered to. No foreign key: a delivery stays said when that business goes.';
update public.invoice_link_deliveries d set target_workspace_id = l.target_workspace_id
  from public.billing_party_links l where l.id = d.link_id;

-- Whether two businesses are both live or both for testing: only then does an invoice, a quote or an order go from one to the
-- other. False where one of them does not exist.
create or replace function public.businesses_share_environment(p_a uuid, p_b uuid)
returns boolean language sql stable security definer set search_path = '' as $fn$
  select exists (select 1 from public.workspaces a join public.workspaces b on (a.environment = 'dev') = (b.environment = 'dev')
                  where a.id = p_a and b.id = p_b);
$fn$;
revoke execute on function public.businesses_share_environment(uuid, uuid) from public, anon, authenticated;

-- restates 1411: whether both are live or both for testing is asked of the helper
create or replace function public.interworkspace_pair(p_seller uuid, p_buyer uuid, p_quote boolean, p_member uuid default null, p_supplier uuid default null)
returns table (billing_link_id uuid, member_id uuid, party_link_id uuid, supplier_id uuid)
language plpgsql security definer set search_path = '' as $fn$
begin
  if p_seller is not null and p_buyer is not null then
    perform public.business_link_pair_lock(p_seller, p_buyer);
    -- ending a link takes no pair lock but writes its row: held here, the end waits for this or was before it
    select l.id, l.member_id into billing_link_id, member_id from public.billing_party_links l
     where l.workspace_id = p_seller and l.target_workspace_id = p_buyer and l.state = 'confirmed'
       and (p_member is null or l.member_id = p_member) order by l.id limit 1 for share;
    select l.id, l.supplier_id into party_link_id, supplier_id from public.party_links l
     where l.workspace_id = p_buyer and l.target_workspace_id = p_seller and l.subject_kind = 'supplier' and l.state = 'confirmed'
       and (p_supplier is null or l.supplier_id = p_supplier) order by l.id limit 1 for share;
  end if;
  if billing_link_id is null or party_link_id is null then
    raise exception 'the two businesses are not linked both ways' using errcode = 'DKQ22', detail = 'no_link';
  end if;
  if not public.businesses_share_environment(p_seller, p_buyer) then
    raise exception 'a live business and a test business exchange nothing' using errcode = 'DKQ22', detail = 'copy';
  end if;
  if (public.feature_effective(p_seller, 'interWorkspaceOrders') and public.feature_effective(p_seller, 'salesOrders')
      and (not p_quote or public.feature_effective(p_seller, 'customerQuotes'))
      and public.feature_effective(p_buyer, 'interWorkspaceOrders') and public.feature_effective(p_buyer, 'purchases')
      and public.feature_effective(p_buyer, 'purchaseOrders')) is not true then
    raise exception 'orders with linked businesses are not switched on at both' using errcode = 'DKQ22', detail = 'feature';
  end if;
  return next;
end;
$fn$;
revoke execute on function public.interworkspace_pair(uuid, uuid, boolean, uuid, uuid) from public, anon, authenticated;

-- Delivers one issued invoice to the linked business its customer is, once: to p_business_id, or to the only one linked. What
-- was delivered first, the invoice or a credit note of it, decides where the others go.
drop function if exists public.deliver_linked_invoice_v1(uuid, uuid);
-- restates 1385: the choice among several businesses, and the business of the first delivery
create or replace function public.deliver_linked_invoice_v1(p_invoice_id uuid, p_request_id uuid, p_business_id uuid default null)
returns jsonb language plpgsql security definer set search_path = '' as $fn$
declare
  v_inv public.invoices;
  v_first public.invoice_link_deliveries;
  v_first_name text;
  v_linked uuid[];
  v_buyer uuid := p_business_id;
  v_link uuid;
  v_supplier_link uuid;
begin
  -- held to the end, so that a cancellation comes before the delivery or after it
  select i.* into v_inv from public.invoices i where i.id = p_invoice_id for share;
  if v_inv.id is null or public.mcp_is_delegated()
     or not public.has_permission(v_inv.workspace_id, 'issueInvoices')
     or v_inv.voided_at is not null or v_inv.kind = 'settlement' then
    raise exception 'unknown invoice' using errcode = 'DKN01';
  end if;
  if p_request_id is null or exists (
       select 1 from public.invoice_link_deliveries d
        where d.workspace_id = v_inv.workspace_id and d.request_id = p_request_id and d.invoice_id <> v_inv.id) then
    raise exception 'a delivery needs a request of its own' using errcode = 'DK409';
  end if;
  -- an invoice and its credit notes go one after the other: two sent at once would both be the first
  perform pg_advisory_xact_lock(hashtextextended('linked-invoice:' || coalesce(v_inv.credit_of_invoice_id, v_inv.id), 1455));
  select d.* into v_first from public.invoice_link_deliveries d join public.invoices i on i.id = d.invoice_id
   where i.workspace_id = v_inv.workspace_id
     and coalesce(v_inv.credit_of_invoice_id, v_inv.id) in (i.id, i.credit_of_invoice_id)
   order by d.delivered_at, d.id limit 1;
  if v_first.id is not null then
    v_first_name := coalesce((select w.name from public.workspaces w where w.id = v_first.target_workspace_id), v_inv.member_name);
    if p_business_id <> v_first.target_workspace_id or p_business_id is not null and v_first.target_workspace_id is null then
      return jsonb_build_object('state', 'not_delivered', 'reason', 'other_business', 'business', v_first_name);
    end if;
    -- said once, it stays said: a change at the buyer or of the link since then is not told
    if exists (select 1 from public.invoice_link_deliveries d where d.invoice_id = v_inv.id) then
      return jsonb_build_object('state', 'delivered');
    end if;
    v_buyer := v_first.target_workspace_id;
  elsif v_buyer is null then
    select array_agg(distinct l.target_workspace_id) into v_linked from public.billing_party_links l
     where l.workspace_id = v_inv.workspace_id and l.member_id = v_inv.member_id and l.state = 'confirmed';
    if cardinality(v_linked) > 1 then
      return jsonb_build_object('state', 'not_delivered', 'reason', 'choose');
    end if;
    v_buyer := v_linked[1];
  end if;
  if v_buyer is not null then
    perform public.business_link_pair_lock(v_inv.workspace_id, v_buyer);
    -- ending a link takes no pair lock but writes its row: held here, the end waits for this delivery or was before it
    select l.id into v_link from public.billing_party_links l
     where l.workspace_id = v_inv.workspace_id and l.member_id = v_inv.member_id and l.target_workspace_id = v_buyer
       and l.state = 'confirmed' order by l.id limit 1 for share;
    select l.id into v_supplier_link from public.party_links l
     where l.workspace_id = v_buyer and l.target_workspace_id = v_inv.workspace_id and l.subject_kind = 'supplier'
       and l.supplier_id is not null and l.state = 'confirmed' order by l.id limit 1 for share;
  end if;
  if v_link is null or v_supplier_link is null then
    return jsonb_strip_nulls(jsonb_build_object('state', 'not_delivered', 'reason', 'no_link', 'ended_with', v_first_name));
  end if;
  if not public.businesses_share_environment(v_inv.workspace_id, v_buyer) then
    return jsonb_build_object('state', 'not_delivered', 'reason', 'copy');
  end if;
  if not public.feature_effective(v_buyer, 'purchases') then
    return jsonb_build_object('state', 'not_delivered', 'reason', 'no_purchases');
  end if;
  perform public.einvoice_inbox_put_linked(v_inv, v_buyer, v_supplier_link);
  insert into public.invoice_link_deliveries (workspace_id, invoice_id, link_id, target_workspace_id, request_id)
  values (v_inv.workspace_id, v_inv.id, v_link, v_buyer, p_request_id);
  return jsonb_build_object('state', 'delivered');
end;
$fn$;
revoke execute on function public.deliver_linked_invoice_v1(uuid, uuid, uuid) from public, anon;
grant execute on function public.deliver_linked_invoice_v1(uuid, uuid, uuid) to authenticated;

-- Where each invoice of the business was delivered first and when, for whoever issues invoices; one that is not in the answer
-- was not delivered. A business that is gone is named as the invoice names its customer.
drop function if exists public.invoice_link_deliveries_v1(uuid);
-- restates 1385: the business beside the day
create or replace function public.invoice_link_deliveries_v1(p_workspace_id uuid)
returns table (invoice_id uuid, delivered_at timestamptz, business_id uuid, business text)
language plpgsql stable security definer set search_path = '' as $fn$
begin
  if public.mcp_is_delegated() or not public.has_permission(p_workspace_id, 'issueInvoices') then
    raise exception 'deliveries are read by whoever issues invoices' using errcode = 'DKN01';
  end if;
  return query
  select distinct on (d.invoice_id) d.invoice_id, d.delivered_at, d.target_workspace_id, coalesce(w.name, i.member_name)
    from public.invoice_link_deliveries d join public.invoices i on i.id = d.invoice_id
    left join public.workspaces w on w.id = d.target_workspace_id
   where d.workspace_id = p_workspace_id
   order by d.invoice_id, d.delivered_at, d.id;
end;
$fn$;
revoke execute on function public.invoice_link_deliveries_v1(uuid) from public, anon;
grant execute on function public.invoice_link_deliveries_v1(uuid) to authenticated;

select public.set_deskilo_schema_version(1455);
