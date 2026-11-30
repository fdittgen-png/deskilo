-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.supplier_item_terms_v1(p_workspace_id uuid, p_supplier_id uuid, p_item_id uuid, p_variant_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_row public.supplier_item_mappings;
begin
  -- who may read: whoever reads the articles themselves (viewStock or manageStock, the table's own policy) and whoever places orders
  begin
    perform public.command_actor(p_workspace_id, 'managePurchases', null, 'not allowed to read what a supplier sells');
  exception when sqlstate 'DKN01' then
    begin
      perform public.command_actor(p_workspace_id, 'manageStock', null, 'not allowed to read what a supplier sells');
    exception when sqlstate 'DKN01' then
      perform public.command_actor(p_workspace_id, 'viewStock', null, 'not allowed to read what a supplier sells');
    end;
  end;
  if not public.feature_effective(p_workspace_id, 'stockManagement') then return null; end if;
  select * into v_row from public.supplier_item_mappings m
   where m.workspace_id = p_workspace_id and m.supplier_id = p_supplier_id and m.item_id = p_item_id and m.active
     and (m.variant_id is null or m.variant_id is not distinct from p_variant_id)
   order by (m.variant_id is not null) desc, m.preferred desc, m.article_ref, m.id
   limit 1;
  if v_row.id is null then return null; end if;
  return jsonb_build_object(
    'mapping_id', v_row.id,
    'article_ref', v_row.article_ref,
    'purchase_unit', v_row.purchase_unit,
    'purchase_description', v_row.purchase_description,
    'net_price_cents', v_row.net_price_cents,
    'price_currency', v_row.price_currency,
    'min_order_quantity', v_row.min_order_quantity,
    'order_multiple', v_row.order_multiple,
    'lead_days', v_row.lead_days);
end;
$function$
