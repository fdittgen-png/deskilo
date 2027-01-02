-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_line_compute(p_workspace_id uuid, p_line jsonb, p_index integer, p_currency text, p_tax_point date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_ws public.workspaces;
  v_regime text;
  v_pct numeric := 0;
  v_rate uuid;
  v_default_rate uuid;
  v_item uuid;
  v_supply text := coalesce(p_line ->> 'supply', '');
  v_calc_supply text;
  v_cat text := '';
  v_zero text;
  v_out jsonb;
  v_line jsonb;
  v_pre text := 'line_' || p_index || '_';
begin
  if v_supply not in ('general', 'property', 'goods') then
    return jsonb_build_object('line', null, 'missing', jsonb_build_array(v_pre || 'supply'));
  end if;
  select * into v_ws from public.workspaces where id = p_workspace_id;
  v_regime := coalesce(v_ws.vat_regime, 'not_subject');
  v_zero := public.vat_zero_category(p_workspace_id, v_regime, p_tax_point);
  v_calc_supply := case when v_supply = 'goods' then 'general' else v_supply end;
  if v_regime = 'vat_registered' then
    begin v_item := nullif(p_line ->> 'item_id', '')::uuid; exception when others then v_item := null; end;
    select r.id into v_default_rate from public.vat_rates r
     where r.workspace_id = p_workspace_id and r.is_default and r.active order by r.valid_from desc limit 1;
    begin
      v_rate := coalesce(nullif(p_line ->> 'vat_rate_id', '')::uuid,
                         public.item_rate_in_force(p_workspace_id, v_item, 'vat_rate_id'),
                         v_default_rate);
    exception when others then v_rate := null; end;
    if v_rate is null or not exists (select 1 from public.vat_rates r where r.id = v_rate and r.workspace_id = p_workspace_id) then
      return jsonb_build_object('line', null, 'missing', jsonb_build_array(v_pre || 'vat_rate'));
    end if;
    v_pct := public.vat_rate_percent_at(v_rate, p_tax_point);
    if v_pct is null then
      return jsonb_build_object('line', null, 'missing', jsonb_build_array(v_pre || 'vat_rate'));
    end if;
  end if;
  -- a counter sale is a domestic sale to a consumer, in the seller's own country
  v_cat := public.supply_vat_category_for(p_workspace_id, p_tax_point, 'domestic', v_calc_supply, v_regime,
             v_ws.country_code, v_ws.country_code, 'consumer', true);
  if v_cat <> '' then v_pct := 0; end if;
  v_out := public.standalone_invoice_line_v1(p_line || jsonb_build_object('supply', v_calc_supply), p_index, p_currency, v_pct,
             case when v_cat <> '' then v_cat when v_pct > 0 then 'S' else v_zero end, p_tax_point);
  if jsonb_array_length(v_out -> 'missing') > 0 then
    return v_out;
  end if;
  v_line := v_out -> 'line';
  if v_supply = 'goods' then
    v_line := jsonb_set(jsonb_set(jsonb_set(v_line, '{kind}', '"goods"'), '{supply}', '"goods"'), '{commercial,supply}', '"goods"');
  end if;
  return jsonb_build_object('missing', '[]'::jsonb, 'line', v_line);
end;
$function$
