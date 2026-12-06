-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_offline_body_total(p_workspace_id uuid, p_body jsonb, p_digits integer)
 RETURNS bigint
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  l jsonb;
  v_sum bigint := 0;
  v_qty numeric;
  v_unit numeric;
  v_base numeric;
  v_item public.services;
begin
  if coalesce(jsonb_typeof(p_body -> 'lines'), '') <> 'array' then
    return null;
  end if;
  for l in select value from jsonb_array_elements(p_body -> 'lines') loop
    if jsonb_typeof(l) <> 'object' then
      return null;
    end if;
    begin
      v_qty := (l ->> 'quantity')::numeric;
      if v_qty is null or v_qty <= 0 then
        return null;
      end if;
      if coalesce(l ->> 'unit_price', '') <> '' then
        -- read as the price check reads it: per base quantity, which must be a positive decimal; another reading of the
        -- same line could raise the bound past what the check allowed
        v_base := coalesce(nullif(l ->> 'base_quantity', ''), '1')::numeric;
        if v_base is null or v_base <= 0 then
          return null;
        end if;
        v_unit := (l ->> 'unit_price')::numeric / v_base * (10::numeric ^ p_digits);
      else
        select * into v_item from public.services s where s.id = (l ->> 'item_id')::uuid and s.workspace_id = p_workspace_id;
        if v_item.id is null then
          return null;
        end if;
        v_unit := coalesce(public.item_promo_price(v_item), v_item.price_cents);   -- #4681: its price of the day
      end if;
      v_sum := v_sum + round(v_unit * v_qty)::bigint;
    exception when invalid_text_representation or numeric_value_out_of_range or division_by_zero then
      return null;
    end;
  end loop;
  return v_sum;
end;
$function$
