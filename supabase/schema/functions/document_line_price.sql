-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.document_line_price(p_workspace_id uuid, p_member_id uuid, p_item_id uuid, p_variant_id uuid, p_unit text, p_on date, p_currency text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_none constant jsonb := jsonb_build_object('found', false, 'unit_price', null, 'basis', null,
    'list_unit_price', null, 'discount_percent', null, 'agreed_from', null, 'source', 'none');
  v_item public.services;
  v_currency text;
  v_scale numeric;
  v_unit text;
  v_variant public.item_variants;
  v_list bigint;
  v_today bigint;
  v_deal public.price_negotiations;
  v_agreed bigint;
  v_less bigint;
  v_price bigint;
  v_percent numeric;
  v_source text;
begin
  select w.currency_code into v_currency from public.workspaces w where w.id = p_workspace_id;
  -- a price is configured in the business's currency only: it is never read as an amount of another one
  if p_item_id is null or upper(btrim(coalesce(p_currency, v_currency))) is distinct from v_currency then
    return v_none;
  end if;
  select * into v_item from public.services s where s.id = p_item_id and s.workspace_id = p_workspace_id;
  if v_item.id is null then
    return v_none;
  end if;
  if p_variant_id is not null then
    select * into v_variant from public.item_variants v
     where v.id = p_variant_id and v.item_id = p_item_id and v.workspace_id = p_workspace_id;
    if v_variant.id is null then
      return v_none;
    end if;
  end if;
  -- a service has one price, whatever its line calls the unit
  v_unit := case when v_item.stockable then p_unit end;
  if p_member_id is not null and public.feature_effective(p_workspace_id, 'priceNegotiations') then
    select * into v_deal from public.price_negotiations n
     where n.workspace_id = p_workspace_id and n.member_id = p_member_id and n.status = 'active' and n.valid_from <= p_on;
  end if;
  begin
    if v_variant.price_cents is not null then
      v_list := public.item_unit_price_from(p_workspace_id, p_item_id, v_unit, v_variant.price_cents, false);
      v_today := v_list;
    else
      v_list := public.item_unit_price_from(p_workspace_id, p_item_id, v_unit, v_item.price_cents, true);
      v_today := public.item_unit_price(p_workspace_id, p_item_id, v_unit);
    end if;
    v_agreed := (v_deal.items -> 'services' ->> p_item_id::text)::bigint;
    if v_agreed is not null then
      v_agreed := public.item_unit_price_from(p_workspace_id, p_item_id, v_unit, v_agreed, false);
    end if;
  exception when sqlstate 'DKG02' or sqlstate 'DKG04' then
    -- the item has no price in this unit
    return v_none;
  end;
  v_less := round(v_list * (100 - v_deal.discount_percent) / 100);
  if v_agreed is not null then
    v_price := v_agreed;
    v_source := 'negotiated_price';
  elsif v_less < v_today then
    v_price := v_less;
    v_percent := v_deal.discount_percent;
    v_source := 'negotiated_discount';
  else
    v_price := v_today;
    v_source := case when v_today <> v_list then 'promo' else 'list' end;
  end if;
  v_scale := 10::numeric ^ public.currency_minor_digits(v_currency);
  return jsonb_build_object('found', true, 'unit_price', trim_scale(v_price / v_scale)::text, 'basis', 'gross',
    'list_unit_price', trim_scale(v_list / v_scale)::text, 'discount_percent', trim_scale(v_percent)::text,
    'agreed_from', case when v_source in ('negotiated_price', 'negotiated_discount') then v_deal.valid_from end,
    'source', v_source);
end
$function$
