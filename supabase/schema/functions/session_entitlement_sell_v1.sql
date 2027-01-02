-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_entitlement_sell_v1(p_workspace_id uuid, p_request_id uuid, p_holder uuid, p_product_id uuid, p_policy text, p_reason text, p_start date DEFAULT NULL::date)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_policy text := coalesce(nullif(p_policy, ''), 'settled');
begin
  if char_length(btrim(coalesce(p_reason, ''))) > 200 then
    perform public.refuse('DKO07', '{"reason": "reason_too_long"}'::jsonb, 'a reason is at most 200 characters');
  end if;
  if p_request_id is null or v_policy not in ('settled', 'credit') then
    perform public.refuse('DKO07', '{"reason": "sale_shape"}'::jsonb, 'a sale names its request and its policy');
  end if;
  if not public.has_permission(p_workspace_id, 'issueInvoices') then
    perform public.refuse('DKN01', null, 'a pass is sold by whoever issues the invoices');
  end if;
  -- the reason travels only with a sale on credit, empty when none was given, so the core refuses it as before
  return public.session_entitlement_sell_from(p_workspace_id, p_request_id, p_holder, p_product_id,
                                              case when v_policy = 'credit' then coalesce(p_reason, '') end, null, p_start, true);
end;
$function$
