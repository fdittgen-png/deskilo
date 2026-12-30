-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counterparts_v1(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_may record;
begin
  if auth.uid() is null then raise exception 'linked orders are read by whoever writes them' using errcode = 'DKN01'; end if;
  if public.mcp_is_delegated() then raise exception 'linked orders are read in the app, not by an assistant' using errcode = 'DKN01'; end if;
  v_may := public.interworkspace_rights(p_workspace_id);
  return coalesce((
    select jsonb_agg(public.interworkspace_side(x.o, x.side) || jsonb_build_object(
        'id', (x.o).id, 'side', x.side, 'partner_id', case when not x.received then x.partner end, 'partner_name', coalesce(w.name, public.business_name_kept(x.partner)), 'origin', (x.o).origin, 'received', x.received,
        'state', case when (x.o).state <> 'refused' and not s.stands then 'ended' else (x.o).state end,
        'can_answer', x.received and (x.o).state = 'proposed' and s.stands and public.interworkspace_current(x.o),
        'can_add_items', x.side = 'buyer' and x.received and v_may.adds and (x.o).state in ('proposed', 'linked') and s.stands,
        'version', (x.o).version, 'revision', (x.o).document_revision, 'payload', (x.o).payload,
        'reason', (x.o).reason, 'proposed_at', (x.o).proposed_at, 'answered_at', (x.o).answered_at,
        'documents', case x.side when 'seller' then jsonb_strip_nulls(jsonb_build_object('quote', (x.o).quote_id, 'sales_order', (x.o).sales_order_id))
                                 else jsonb_strip_nulls(jsonb_build_object('purchase_order', (x.o).purchase_order_id)) end,
        'versions', (select jsonb_agg(v.e - 'digest' || jsonb_build_object('change', public.interworkspace_terms_change(v.before -> 'payload', v.e -> 'payload')) order by v.i)
           from (select h.e, h.i, lag(h.e) over (order by h.i) as before
                   from jsonb_array_elements((x.o).history || jsonb_build_array(jsonb_build_object('version', (x.o).version, 'revision', (x.o).document_revision,
                     'payload', (x.o).payload, 'proposed_at', (x.o).proposed_at, 'reason', (x.o).reason))) with ordinality h(e, i)) v),
        'lines', case when x.received then (select jsonb_agg(jsonb_build_object('id', l.e -> 'id', 'item_id', f.item_id,
             'item', case when f.item_id is not null then 'mapped' when (l.e ->> 'service')::boolean then 'service' else 'unmapped' end) order by l.i)
           from jsonb_array_elements((x.o).payload -> 'lines') with ordinality l(e, i)
           left join lateral (select b.item_id from public.interworkspace_line_item(p_workspace_id, pl.supplier_id, (x.o).items, l.e) b where x.side = 'buyer'
                              union all select c.item_id from public.interworkspace_seller_item(p_workspace_id, bl.member_id, l.e ->> 'article_code') c where x.side = 'seller') f on true) end)
      order by (x.o).proposed_at desc, (x.o).id)
      from (select o, 'seller' as side, o.origin = 'purchase_order' as received, o.buyer_workspace_id as partner from public.interworkspace_orders o
             where o.workspace_id = p_workspace_id and v_may.sells
            union all
            select o, 'buyer', o.origin <> 'purchase_order', o.workspace_id from public.interworkspace_orders o
             where o.buyer_workspace_id = p_workspace_id and v_may.buys) x
      left join public.workspaces w on w.id = x.partner
      left join public.party_links pl on pl.id = (x.o).party_link_id and pl.workspace_id = (x.o).buyer_workspace_id
      left join public.billing_party_links bl on bl.id = (x.o).billing_link_id and bl.workspace_id = (x.o).workspace_id
     cross join lateral (select public.interworkspace_stands(x.o) as stands) s), '[]'::jsonb);
end;
$function$
