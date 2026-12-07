-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.customer_order_actor(p_workspace uuid)
 RETURNS members
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if auth.uid() is null then raise exception 'only the issuer of the business writes an order' using errcode = 'DKN01'; end if;
  if public.mcp_is_delegated() then
    raise exception 'orders are written in the app, not by an assistant' using errcode = 'DKQ07';
  end if;
  if public.feature_effective(p_workspace, 'salesOrders') is not true then
    raise exception 'sales orders are not switched on in this business' using errcode = 'DKQ10';
  end if;
  return public.issuing_member(p_workspace);
end
$function$
