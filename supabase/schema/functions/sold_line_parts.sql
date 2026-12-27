-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.sold_line_parts(p_workspace_id uuid, p_item_id uuid, p_variant_id uuid, p_from uuid, p_unit text, p_quantity numeric, p_day date, p_taken jsonb DEFAULT NULL::jsonb, p_below boolean DEFAULT false)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  c record;
  v_parts jsonb := '[]'::jsonb;
  v_detail text;
begin
  if not exists (select 1 from public.item_composition_in_use(p_item_id, p_variant_id, p_day)) then
    return null;
  end if;
  -- which components leave depends on the variant: it is named, never guessed
  if p_variant_id is null and exists (select 1 from public.item_variants v where v.item_id = p_item_id and v.active) then
    raise exception 'this item has variants: the sale must name its variant' using errcode = 'DKG12';
  end if;
  for c in select * from public.sold_components(p_item_id, p_variant_id, p_unit, p_quantity, p_day) loop
    begin
      v_parts := v_parts || (
        select coalesce(jsonb_agg(x.value || jsonb_strip_nulls(jsonb_build_object('item_id', c.item_id, 'variant_id', c.variant_id,
                                                                                  'composition_id', c.composition_id)) order by x.ordinality), '[]'::jsonb)
          from jsonb_array_elements(public.counter_goods_parts(p_workspace_id, c.item_id, c.variant_id, p_from, trim_scale(c.quantity)::text,
                 (select s.inventory_unit from public.services s where s.id = c.item_id), '{}'::jsonb, coalesce(p_taken, '{}'::jsonb), p_below))
               with ordinality x);
    exception when sqlstate 'DKG03' then
      get stacked diagnostics v_detail = pg_exception_detail;
      -- away from the till a shortage is told with its place, as the invoice and the delivery tell it
      if p_taken is null then
        v_detail := public.stock_short_facts(c.item_id, p_from, (v_detail::jsonb ->> 'held')::numeric, c.quantity)::text;
      end if;
      raise exception '%', sqlerrm using errcode = 'DKG03', detail = v_detail, hint = public.item_part_name(c.item_id, c.variant_id);
    end;
  end loop;
  return v_parts;
end;
$function$
