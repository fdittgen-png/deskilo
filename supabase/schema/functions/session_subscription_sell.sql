-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_subscription_sell(p_workspace_id uuid, p_request_id uuid, p_holder uuid, p_product session_entitlement_products, p_start date, p_credit_reason text, p_seller uuid, p_due date, p_goes_on boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_s public.session_subscriptions;
  v_e public.session_entitlements;
begin
  -- the same request sent twice at once: the second waits here and then finds the sale of the first
  perform pg_advisory_xact_lock(hashtext(p_workspace_id::text));
  select * into v_e from public.session_entitlements e where e.workspace_id = p_workspace_id and e.request_id = p_request_id;
  if v_e.id is not null then
    if v_e.member_id is distinct from p_holder or v_e.product_id is distinct from p_product.id then
      perform public.refuse('DKO10', null, 'this request id already holds another sale');
    end if;
    return jsonb_build_object('entitlement_id', v_e.id, 'invoice_id', v_e.source_invoice_id, 'state', v_e.state, 'replayed', true);
  end if;
  insert into public.session_subscriptions (workspace_id, member_id, product_id, product, start_date, opened_by_member_id,
                                            credit_by_member_id, credit_reason, request_id)
  values (p_workspace_id, p_holder, p_product.id,
          -- a month lasts a month: a number of days on the product never moves it when it is paid
          (public.session_entitlement_snapshot(p_product) - 'validity_days')
            || jsonb_build_object('price_minor', p_product.price_minor, 'currency', p_product.currency),
          p_start, p_seller, case when p_credit_reason is not null then p_seller end, btrim(p_credit_reason), p_request_id)
  returning * into v_s;
  v_e := public.session_subscription_month(v_s, to_char(p_start, 'YYYY-MM'), p_due, p_request_id);
  if not p_goes_on then
    perform public.session_subscription_end(v_s, public.session_subscription_month_end(v_s),
                                            md5('session_subscription_one_month:' || p_request_id::text)::uuid, null);
  end if;
  return jsonb_build_object('entitlement_id', v_e.id, 'invoice_id', v_e.source_invoice_id, 'state', v_e.state, 'replayed', false);
end;
$function$
