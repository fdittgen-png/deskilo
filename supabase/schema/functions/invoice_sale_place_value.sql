-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_sale_place_value(p_workspace_id uuid, p_value jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v text := btrim(coalesce(p_value #>> '{}', ''));
  v_ids uuid[];
begin
  if v = '' then
    return to_jsonb(''::text);
  end if;
  if v ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then
    if not public.invoice_sale_place_eligible(p_workspace_id, v::uuid) then
      perform public.stock_config_refuse('stock.invoice_sale_place', 'place_unusable');
    end if;
    return to_jsonb(lower(v));
  end if;
  select coalesce(array_agg(sl.id), '{}') into v_ids
    from public.stock_locations sl
   where sl.workspace_id = p_workspace_id and sl.code = v and public.invoice_sale_place_eligible(p_workspace_id, sl.id);
  if cardinality(v_ids) <> 1 then
    perform public.stock_config_refuse('stock.invoice_sale_place', case when cardinality(v_ids) = 0 then 'place_unknown' else 'place_ambiguous' end);
  end if;
  return to_jsonb(v_ids[1]::text);
end;
$function$
