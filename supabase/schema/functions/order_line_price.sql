-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.order_line_price(p_workspace_id uuid, p_member_id uuid, p_item_id uuid, p_variant_id uuid, p_unit text, p_on date, p_currency text, p_discount numeric)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_price jsonb := public.document_line_price(p_workspace_id, p_member_id, p_item_id, p_variant_id, p_unit, p_on, p_currency);
  v_digits integer;
begin
  if p_discount is null or v_price ->> 'list_unit_price' is null then
    return v_price;
  end if;
  -- a price is configured in the business's currency only
  select public.currency_minor_digits(w.currency_code) into v_digits from public.workspaces w where w.id = p_workspace_id;
  return v_price || jsonb_build_object(
    'unit_price', trim_scale(round((v_price ->> 'list_unit_price')::numeric * (100 - p_discount) / 100, v_digits))::text,
    'discount_percent', trim_scale(p_discount)::text, 'agreed_from', null, 'source', 'order_discount',
    'negotiated_unit_price', case when v_price ->> 'source' in ('negotiated_price', 'negotiated_discount')
                                  then v_price -> 'unit_price' end);
end
$function$
