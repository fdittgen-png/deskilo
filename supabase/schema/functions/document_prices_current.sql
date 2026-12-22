-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.document_prices_current(p_workspace_id uuid, p_member_id uuid, p_lines jsonb, p_on date, p_currency text, p_returns text, p_order uuid, p_discount numeric DEFAULT NULL::numeric)
 RETURNS void
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_changed text[] := '{}';
  v_line jsonb;
  v_idx bigint;
  v_item uuid;
  v_source text;
  v_price jsonb;
  v_found boolean;
begin
  if p_currency is not null
     and p_currency is distinct from (select w.currency_code from public.workspaces w where w.id = p_workspace_id) then
    return;
  end if;
  for v_line, v_idx in select e, i from jsonb_array_elements(p_lines) with ordinality t(e, i) loop
    v_item := coalesce(v_line ->> 'item_id', v_line ->> 'service_id')::uuid;
    v_source := coalesce(v_line ->> 'price_source', 'manual');
    if v_item is null or v_source = 'manual'
       or public.document_line_agreed(p_workspace_id, v_line, v_source, p_returns, p_order, p_currency) is not null then
      continue;
    end if;
    v_price := public.order_line_price(p_workspace_id, p_member_id, v_item, (v_line ->> 'variant_id')::uuid,
                                       v_line #>> '{unit,code}', p_on, p_currency, p_discount);
    v_found := (v_price ->> 'found')::boolean;
    if (v_found and ((v_price ->> 'unit_price')::numeric <> (v_line ->> 'unit_price')::numeric
                     or v_price ->> 'basis' <> v_line ->> 'basis'))
       or (not v_found and v_source <> 'none') then
      v_changed := v_changed || ('line_' || v_idx || '_unit_price:' || (v_line ->> 'unit_price') || ':'
                                 || coalesce(v_price ->> 'unit_price', ''));
    end if;
  end loop;
  if cardinality(v_changed) > 0 then
    raise exception 'a configured price changed since the draft was saved' using errcode = 'DKQ13',
      detail = array_to_string(v_changed, ',');
  end if;
end
$function$
