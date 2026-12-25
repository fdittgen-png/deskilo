-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.deliver_linked_invoice_v1(p_invoice_id uuid, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_inv public.invoices;
  v_buyer uuid;
  v_link uuid;
  v_supplier_link uuid;
begin
  -- held to the end, so that a cancellation comes before the delivery or after it
  select i.* into v_inv from public.invoices i where i.id = p_invoice_id for share;
  if v_inv.id is null or auth.uid() is null or public.mcp_is_delegated()
     or not public.has_permission(v_inv.workspace_id, 'issueInvoices')
     or v_inv.voided_at is not null or v_inv.kind = 'settlement' then
    raise exception 'unknown invoice' using errcode = 'DKN01';
  end if;
  if p_request_id is null or exists (
       select 1 from public.invoice_link_deliveries d
        where d.workspace_id = v_inv.workspace_id and d.request_id = p_request_id and d.invoice_id <> v_inv.id) then
    raise exception 'a delivery needs a request of its own' using errcode = 'DK409';
  end if;
  select l.target_workspace_id into v_buyer from public.billing_party_links l
   where l.workspace_id = v_inv.workspace_id and l.member_id = v_inv.member_id and l.state = 'confirmed'
   order by l.id limit 1;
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
    return jsonb_build_object('state', 'not_delivered', 'reason', 'no_link');
  end if;
  -- said once, it stays said: a change at the buyer since then is not told
  if exists (select 1 from public.invoice_link_deliveries d where d.invoice_id = v_inv.id and d.link_id = v_link) then
    return jsonb_build_object('state', 'delivered');
  end if;
  if exists (select 1 from public.workspaces s join public.workspaces b on b.id = v_buyer
              where s.id = v_inv.workspace_id and s.environment = 'dev' and b.environment <> 'dev') then
    return jsonb_build_object('state', 'not_delivered', 'reason', 'copy');
  end if;
  if not public.feature_effective(v_buyer, 'purchases') then
    return jsonb_build_object('state', 'not_delivered', 'reason', 'no_purchases');
  end if;
  perform public.einvoice_inbox_put_linked(v_inv, v_buyer, v_supplier_link);
  insert into public.invoice_link_deliveries (workspace_id, invoice_id, link_id, request_id)
  values (v_inv.workspace_id, v_inv.id, v_link, p_request_id);
  return jsonb_build_object('state', 'delivered');
end;
$function$
