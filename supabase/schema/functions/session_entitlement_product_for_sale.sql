-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_entitlement_product_for_sale(p_workspace_id uuid, p_product_id uuid, p_holder uuid)
 RETURNS session_entitlement_products
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  v_p public.session_entitlement_products;
begin
  if not public.feature_effective(p_workspace_id, 'sessionPasses') then
    perform public.refuse('DKN01', null, 'the session passes are off');
  end if;
  select * into v_p from public.session_entitlement_products p where p.workspace_id = p_workspace_id and p.id = p_product_id and p.unit = 'session';
  if v_p.id is null or not v_p.active then
    perform public.refuse('DKO07', '{"reason": "product_unknown"}'::jsonb, 'no such product on sale');
  end if;
  if not exists (select 1 from public.members m where m.workspace_id = p_workspace_id and m.id = p_holder) then
    perform public.refuse('DKO07', '{"reason": "holder_unknown"}'::jsonb, 'no such person in this business');
  end if;
  return v_p;
end;
$function$
