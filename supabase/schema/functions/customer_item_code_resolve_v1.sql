-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.customer_item_code_resolve_v1(p_workspace_id uuid, p_customer_id uuid, p_code text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_code text := btrim(coalesce(p_code, ''));
  -- the code as a tag has it; null when it cannot be one
  v_norm text := public.stock_tag_normalize(p_code);
  -- the same only where the business uses tags: a customer's RFID code is found without them
  v_tag text;
  v_gtin text;
  v_articles jsonb;
begin
  -- the right of whoever saves the draft of a quote or an order (issuing_member), for businesses that write only quotes too
  perform public.command_actor(p_workspace_id, 'issueInvoices', null, 'not allowed to write orders');
  if not public.customer_item_codes_on(p_workspace_id) then
    raise exception 'the codes of customers are off in this business' using errcode = 'DKG01';
  end if;
  if not exists (select 1 from public.members m where m.id = p_customer_id and m.workspace_id = p_workspace_id) then
    perform public.stock_config_refuse('customer_id', 'unknown_reference');
  end if;
  v_tag := case when public.feature_effective(p_workspace_id, 'stockTags') then v_norm end;
  v_gtin := public.stock_sgtin96_decode(v_tag) ->> 'gtin14';

  with hits as (
    select 1 as step, c.item_id, c.variant_id, c.unit,
           case when c.unit is not null then 'unit_code' when c.kind = 'gtin' then 'gtin' else 'own_code' end as matched_by
      from public.item_codes c where c.workspace_id = p_workspace_id and c.code = v_code
    union all
    -- the same trade number in another length
    select 2, c.item_id, c.variant_id, c.unit, case when c.unit is not null then 'unit_code' else 'gtin' end
      from public.item_codes c
     where v_code ~ '^[0-9]{8,14}$' and public.stock_gtin_valid(v_code)
       and c.workspace_id = p_workspace_id and c.kind = 'gtin' and lpad(c.code, 14, '0') = lpad(v_code, 14, '0')
    union all
    select 3, g.item_id, coalesce(g.variant_id, l.variant_id, u.variant_id), g.unit_code, 'tag'
      from public.stock_tags g
      left join public.stock_lots l on l.id = g.lot_id
      left join public.stock_tagged_units u on u.id = g.piece_id
     where g.workspace_id = p_workspace_id and g.code = v_tag and g.state = 'active' and g.owner_kind <> 'place'
    union all
    select 4, c.item_id, c.variant_id, c.unit, 'sgtin'
      from public.item_codes c
     where c.workspace_id = p_workspace_id and c.kind = 'gtin' and lpad(c.code, 14, '0') = v_gtin
    union all
    select 5, c.item_id, c.variant_id, c.unit, 'customer_code'
      from public.customer_item_codes c
     where c.workspace_id = p_workspace_id and c.customer_id = p_customer_id and c.active
       and c.code = case when c.kind = 'rfid' then v_norm else v_code end
  ), known as (
    select distinct h.step, h.matched_by, s.name, x.canonical, h.unit, jsonb_strip_nulls(jsonb_build_object(
             'kind', case when x.id is null then 'item' else 'variant' end, 'matched_by', h.matched_by, 'code', v_code,
             'item', jsonb_build_object('id', s.id, 'name', s.name, 'unit', s.inventory_unit),
             'variant', case when x.id is not null then jsonb_build_object('id', x.id, 'label', x.canonical) end,
             'unit', case when h.unit is not null then
               jsonb_build_object('unit', h.unit, 'factor_num', u.factor_num, 'factor_den', u.factor_den) end)) as answer
      from hits h
      join public.services s on s.id = h.item_id and s.active
      left join public.item_variants x on x.id = h.variant_id
      left join public.item_units u on u.item_id = h.item_id and u.unit = h.unit
     where h.variant_id is null or x.active
  )
  select jsonb_agg(k.answer order by lower(k.name), k.canonical nulls first, k.unit nulls first) into v_articles
    from known k where k.step = (select min(step) from known);

  if v_articles is null then
    return jsonb_build_object('kind', 'unknown', 'matched_by', null, 'code', v_code);
  end if;
  -- the same characters under two kinds of code, for two articles or two units: whoever writes the order says which
  if jsonb_array_length(v_articles) > 1 then
    perform public.refuse('DKG11', jsonb_build_object('field', 'code', 'reason', 'code_duplicate', 'articles',
        (select jsonb_agg(jsonb_strip_nulls(jsonb_build_object('item_id', a #> '{item,id}', 'name', a #> '{item,name}',
                  'variant_id', a #> '{variant,id}', 'variant', a #> '{variant,label}', 'unit', a #> '{unit,unit}')) order by i)
           from jsonb_array_elements(v_articles) with ordinality t(a, i))),
      format('the code %s stands for several articles', v_code));
  end if;
  return v_articles -> 0;
end;
$function$
