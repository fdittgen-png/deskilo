-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.interworkspace_pair(p_seller uuid, p_buyer uuid, p_quote boolean, p_member uuid DEFAULT NULL::uuid, p_supplier uuid DEFAULT NULL::uuid, OUT billing_link_id uuid, OUT member_id uuid, OUT party_link_id uuid, OUT supplier_id uuid)
 RETURNS record
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
    raise exception 'the two businesses are not linked both ways' using errcode = 'DKQ18', detail = 'no_link';
  end if;
  if exists (select 1 from public.workspaces s join public.workspaces b on b.id = p_buyer
              where s.id = p_seller and (s.environment = 'dev') <> (b.environment = 'dev')) then
    raise exception 'a copy of a business hands nothing to a live one' using errcode = 'DKQ18', detail = 'copy';
  end if;
  if (public.feature_effective(p_seller, 'interWorkspaceOrders') and public.feature_effective(p_seller, 'salesOrders')
      and (not p_quote or public.feature_effective(p_seller, 'customerQuotes'))
      and public.feature_effective(p_buyer, 'interWorkspaceOrders') and public.feature_effective(p_buyer, 'purchases')
      and public.feature_effective(p_buyer, 'purchaseOrders')) is not true then
    raise exception 'orders with linked businesses are not switched on at both' using errcode = 'DKQ18', detail = 'feature';
  end if;
end;
$function$
