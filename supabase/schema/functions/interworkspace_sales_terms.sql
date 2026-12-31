-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.interworkspace_sales_terms(p_workspace_id uuid, p_reference text, p_lines jsonb, p_frozen jsonb, p_issued_on date, p_valid_until date, p_wanted_on date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_out jsonb := '[]';
  v_total bigint := 0;
  v_in jsonb;
  v_said jsonb;
  v_qty numeric;
  v_net bigint;
  v_cents numeric;
  n int;
begin
  if jsonb_array_length(p_lines) = 0 or jsonb_array_length(p_lines) <> jsonb_array_length(p_frozen -> 'lines') then
    raise exception 'the lines of the document cannot be handed over' using errcode = 'DKQ19', detail = 'document';
  end if;
  for n in 1 .. jsonb_array_length(p_lines) loop
    v_in := p_lines -> (n - 1);
    v_said := p_frozen -> 'lines' -> (n - 1) -> 'commercial';
    v_qty := (v_in ->> 'quantity')::numeric;
    v_net := (v_said #>> '{amounts,net_minor}')::bigint;
    v_cents := case when v_in ->> 'basis' = 'net' and (v_in ->> 'base_quantity')::numeric = 1 then (v_in ->> 'unit_price')::numeric * 100 end;
    if public.interworkspace_price_with_vat(v_in, v_said) is not null then
      v_cents := public.interworkspace_line_net(jsonb_build_object('quantity', '1', 'price_with_vat', public.interworkspace_price_with_vat(v_in, v_said)));
    elsif v_cents is null or v_cents <> trunc(v_cents) or round(v_qty * v_cents) <> v_net then v_cents := v_net / v_qty; end if;
    if v_cents is null or v_cents < 0 or v_cents <> trunc(v_cents) or round(v_qty * v_cents) <> v_net and public.interworkspace_price_with_vat(v_in, v_said) is null then
      raise exception 'line % has no price in whole cents that gives its total', n using errcode = 'DKQ19', detail = 'line_' || n || '_price';
    end if;
    v_total := v_total + v_net;
    v_out := v_out || jsonb_build_array(jsonb_strip_nulls(jsonb_build_object(
      'id', v_in ->> 'line_id', 'description', v_in ->> 'description', 'quantity', v_in ->> 'quantity',
      'unit', case when v_in ? 'unit' then jsonb_build_object('code', v_in #>> '{unit,code}', 'label', v_in #>> '{unit,label}') end,
      'unit_price_cents', v_cents::bigint, 'price_with_vat', public.interworkspace_price_with_vat(v_in, v_said),
      'variant', public.stock_variant_label((v_in ->> 'variant_id')::uuid),
      'article_code', public.interworkspace_seller_code(p_workspace_id, (v_in ->> 'item_id')::uuid, (v_in ->> 'variant_id')::uuid),
      'service', case when v_in ->> 'service_id' is not null or v_in ->> 'supply' = 'property' or jsonb_typeof(v_in -> 'charge') = 'object'
        or v_in ->> 'supply' <> 'goods' and exists (select 1 from public.workspace_units u
             where u.workspace_id = p_workspace_id and u.code = v_in #>> '{unit,code}' and u.dimension = 'time') then true end)));
  end loop;
  if v_total is distinct from (select sum((t ->> 'net_cents')::bigint) from jsonb_array_elements(p_frozen #> '{totals,vat_totals}') t) then
    raise exception 'the lines do not give the total of the document' using errcode = 'DKQ19', detail = 'document';
  end if;
  return jsonb_strip_nulls(jsonb_build_object('reference', p_reference, 'issued_on', p_issued_on, 'valid_until', p_valid_until,
    'wanted_on', p_wanted_on, 'currency', p_frozen #>> '{totals,currency}', 'net_cents', v_total, 'lines', v_out));
end;
$function$
