-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_sale_place(p_workspace_id uuid)
 RETURNS TABLE(place_id uuid, problem text)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v text := nullif(btrim(public.setting_value(p_workspace_id, 'stock.invoice_sale_place') #>> '{}'), '');
  v_ids uuid[];
begin
  if v ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then
    if public.invoice_sale_place_eligible(p_workspace_id, v::uuid) then
      return query select v::uuid, null::text;
    else
      return query select null::uuid, 'stock_sale_place'::text;
    end if;
    return;
  end if;
  -- a code (every installation until now, and the default MAIN): one eligible place carries it, or it is not a choice
  select coalesce(array_agg(sl.id order by sl.created_datetime), '{}') into v_ids
    from public.stock_locations sl
   where sl.workspace_id = p_workspace_id and sl.code = coalesce(v, 'MAIN')
     and public.invoice_sale_place_eligible(p_workspace_id, sl.id);
  if cardinality(v_ids) = 1 then
    return query select v_ids[1], null::text;
  elsif cardinality(v_ids) > 1 then
    return query select null::uuid, 'stock_sale_place_ambiguous'::text;
  else
    return query select null::uuid, 'stock_sale_place'::text;
  end if;
end;
$function$
