-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.document_lines_priced(p_workspace_id uuid, p_member_id uuid, p_sent jsonb, p_lines jsonb, p_stored jsonb, p_on date, p_currency text, p_returns text, p_order uuid, p_discount numeric DEFAULT NULL::numeric, p_discount_was numeric DEFAULT NULL::numeric)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_out jsonb := '[]'::jsonb;
  v_line jsonb;
  v_idx bigint;
  v_sent jsonb;
  v_had jsonb;
  v_same boolean;
  v_item uuid;
  v_source text;
  v_agreed jsonb;
  v_price jsonb;
begin
  for v_line, v_idx in select e, i from jsonb_array_elements(p_lines) with ordinality t(e, i) loop
    v_sent := p_sent -> (v_idx::integer - 1);
    v_item := coalesce(v_line ->> 'item_id', v_line ->> 'service_id')::uuid;
    v_line := v_line - array['price_source', 'list_unit_price', 'discount_percent', 'agreed_from',
                             'negotiated_unit_price'];
    v_had := null;
    select s into v_had
      from jsonb_array_elements(case when jsonb_typeof(p_stored) = 'array' then p_stored else '[]'::jsonb end) s
     where jsonb_typeof(s) = 'object' and s ->> 'line_id' = v_line ->> 'line_id'
     limit 1;
    v_same := v_had is not null
              and public.document_line_price_facts(v_had) = public.document_line_price_facts(v_line);
    if jsonb_typeof(v_sent) = 'object' and v_sent ? 'price_source' then
      v_source := coalesce(nullif(v_sent ->> 'price_source', ''), 'list');
    else
      v_source := coalesce(case when v_same then v_had ->> 'price_source' end, 'manual');
    end if;
    -- an item is priced by its unit, and by its variant where variants have prices of their own: while either is left
    -- out it has no configured price, and none is guessed
    if v_source <> 'manual' and v_line ->> 'supply' = 'goods' and v_item is not null
       and (v_line -> 'unit' is null
            or (v_line ->> 'variant_id' is null and exists (select 1 from public.item_variants x
                  where x.item_id = v_item and x.workspace_id = p_workspace_id and x.active and x.price_cents is not null))) then
      -- nobody typed the price that was sent, so it is not kept either
      v_line := (v_line - 'unit_price') || jsonb_build_object('price_source', 'none');
    elsif v_item is null then
      v_line := v_line || jsonb_build_object('price_source', 'none');
    elsif v_source = 'manual' then
      v_line := v_line || jsonb_build_object('price_source', 'manual');
    else
      -- an accepted price is kept only while the draft still stores it: once a save replaced it, sending it again does
      -- not bring it back. A line the draft does not store is new, and may only repeat a line of the order returned.
      v_agreed := null;
      if p_discount is not distinct from p_discount_was
         and (v_had is null or (v_same and v_had ->> 'price_source' = v_source)) then
        v_agreed := public.document_line_agreed(p_workspace_id,
                                                v_line || jsonb_strip_nulls(jsonb_build_object(
                                                  'discount_percent', v_had -> 'discount_percent')),
                                                v_source, p_returns,
                                                case when v_had is not null then p_order end, p_currency);
      end if;
      if v_agreed is not null then
        v_line := v_line || v_agreed;
      else
        v_price := public.order_line_price(p_workspace_id, p_member_id, v_item, (v_line ->> 'variant_id')::uuid,
                                           v_line #>> '{unit,code}', p_on, p_currency, p_discount);
        v_line := v_line || case when (v_price ->> 'found')::boolean then jsonb_strip_nulls(jsonb_build_object(
            'unit_price', v_price -> 'unit_price', 'basis', v_price -> 'basis', 'base_quantity', '1',
            'price_source', v_price -> 'source', 'list_unit_price', v_price -> 'list_unit_price',
            'discount_percent', v_price -> 'discount_percent', 'agreed_from', v_price -> 'agreed_from',
            'negotiated_unit_price', v_price -> 'negotiated_unit_price'))
          else jsonb_build_object('price_source', 'none') end;
      end if;
    end if;
    v_out := v_out || jsonb_build_array(v_line);
  end loop;
  return v_out;
end
$function$
