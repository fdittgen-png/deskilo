-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.supplier_balances_v1(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_rows jsonb;
begin
  if auth.uid() is null or public.mcp_is_delegated()
     or not coalesce(public.has_permission(p_workspace_id, 'viewFinances')
                     or public.has_permission(p_workspace_id, 'managePurchases'), false) then
    raise exception using errcode = '42501', message = 'supplier payables are not available';
  end if;
  if public.feature_effective(p_workspace_id, 'purchases') is not true then
    raise exception using errcode = '42501', message = 'supplier payables are not available';
  end if;
  with claims as materialized (
    select o.creditor_supplier_id as supplier_id, o.currency, o.state,
           (public.purchase_obligation_json(o)->>'remaining_cents')::bigint as remaining
      from public.purchase_obligations o
     where o.workspace_id = p_workspace_id and o.creditor_kind = 'supplier'
  ), totals as (
    select supplier_id, currency, sum(remaining) as remaining_cents,
           coalesce(sum(remaining) filter (where state = 'held'), 0) as held_cents
      from claims group by supplier_id, currency
  )
  select coalesce(jsonb_agg(jsonb_build_object(
           'supplier_id', supplier_id, 'currency', currency,
           'remaining_cents', remaining_cents, 'held_cents', held_cents
         ) order by supplier_id, currency), '[]'::jsonb)
    into v_rows from totals;
  return jsonb_build_object('rows', v_rows);
end;
$function$
