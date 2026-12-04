-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_subscription_open_v1(p_workspace_id uuid, p_request_id uuid, p_holder uuid, p_product_id uuid, p_start date, p_policy text, p_reason text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_s public.session_subscriptions;
  v_p public.session_entitlement_products;
  v_me uuid;
  v_policy text := coalesce(nullif(p_policy, ''), 'settled');
begin
  if not public.has_permission(p_workspace_id, 'issueInvoices') then
    perform public.refuse('DKN01', null, 'a subscription is opened by whoever issues invoices');
  end if;
  if char_length(btrim(coalesce(p_reason, ''))) > 200 then
    perform public.refuse('DKO07', '{"reason": "reason_too_long"}'::jsonb, 'a reason is at most 200 characters');
  end if;
  if p_request_id is null or p_start is null or v_policy not in ('settled', 'credit') then
    perform public.refuse('DKO07', '{"reason": "subscription_shape"}'::jsonb, 'a subscription names its request, its start and its policy');
  end if;
  select * into v_s from public.session_subscriptions s where s.workspace_id = p_workspace_id and s.request_id = p_request_id;
  if v_s.id is not null then
    return jsonb_build_object('subscription_id', v_s.id, 'state', v_s.state, 'replayed', true);
  end if;
  v_p := public.session_entitlement_product_for_sale(p_workspace_id, p_product_id, p_holder);
  if v_p.kind <> 'membership' then
    perform public.refuse('DKO07', '{"reason": "not_a_membership"}'::jsonb, 'a monthly subscription is of a membership');
  end if;
  if p_start < public.workspace_today(p_workspace_id) then
    perform public.refuse('DKO07', '{"reason": "in_the_past"}'::jsonb, 'a subscription starts today or later');
  end if;
  if v_policy = 'credit' and not public.has_permission(p_workspace_id, 'manageBilling') then
    perform public.refuse('DKN01', null, 'a subscription on credit is decided by whoever manages the billing');
  end if;
  if v_policy = 'credit' and btrim(coalesce(p_reason, '')) = '' then
    perform public.refuse('DKO07', '{"reason": "credit_reason"}'::jsonb, 'a subscription on credit says why');
  end if;
  select m.id into v_me from public.members m where m.workspace_id = p_workspace_id and m.user_id = auth.uid();
  insert into public.session_subscriptions (workspace_id, member_id, product_id, product, start_date, opened_by_member_id,
                                            credit_by_member_id, credit_reason, request_id)
  values (p_workspace_id, p_holder, v_p.id,
          public.session_entitlement_snapshot(v_p) || jsonb_build_object('price_minor', v_p.price_minor, 'currency', v_p.currency),
          p_start, v_me, case when v_policy = 'credit' then v_me end,
          case when v_policy = 'credit' then btrim(p_reason) end, p_request_id)
  returning * into v_s;
  return jsonb_build_object('subscription_id', v_s.id, 'state', v_s.state, 'replayed', false);
end;
$function$
