-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.request_invoice_issue(p_workspace_id uuid, p_member_id uuid, p_period text, p_kind text DEFAULT 'full'::text, p_detailed boolean DEFAULT false, p_allow_zero boolean DEFAULT false, p_buyer_reference text DEFAULT NULL::text, p_purchase_order text DEFAULT NULL::text, p_request_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if p_request_id is not null then
    return public.request_invoice_issue_v1(p_workspace_id, p_member_id, p_period, p_request_id, p_kind, p_detailed, p_allow_zero,
                                           p_buyer_reference, p_purchase_order);
  end if;
  perform public.issuing_member(p_workspace_id);
  perform public.request_not_waiting(p_workspace_id, 'invoice_issue', p_member_id, jsonb_build_object('period', p_period, 'kind', p_kind,
    'detailed', p_detailed, 'allow_zero', p_allow_zero, 'buyer_reference', p_buyer_reference, 'purchase_order', p_purchase_order));
  return public.invoice_issue_asked(p_workspace_id, p_member_id, p_period, p_kind, p_detailed, p_allow_zero, p_buyer_reference, p_purchase_order);
end
$function$
