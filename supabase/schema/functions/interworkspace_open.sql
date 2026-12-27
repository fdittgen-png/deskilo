-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.interworkspace_open(p_workspace_id uuid, p_order interworkspace_orders)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_pair record;
begin
  perform public.require_feature(p_workspace_id, 'interWorkspaceOrders');
  if p_order.state <> 'linked' then raise exception 'the order is not joined' using errcode = 'DKQ20', detail = 'not_open'; end if;
  if not public.interworkspace_stands(p_order) then
    raise exception 'the link of the order has ended' using errcode = 'DKQ22', detail = 'no_link';
  end if;
  select * into v_pair from public.interworkspace_pair(p_order.workspace_id, p_order.buyer_workspace_id, false,
    (select l.member_id from public.billing_party_links l where l.id = p_order.billing_link_id),
    (select l.supplier_id from public.party_links l where l.id = p_order.party_link_id));
  return v_pair.member_id;
end;
$function$
