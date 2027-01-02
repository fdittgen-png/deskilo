-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_entitlement_sell_from(p_workspace_id uuid, p_request_id uuid, p_holder uuid, p_product_id uuid, p_credit_reason text, p_actor members, p_start date, p_goes_on boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_e public.session_entitlements;
  v_p public.session_entitlement_products;
  v_credit boolean := p_credit_reason is not null;
  v_me uuid;
  v_today date;
  v_digits int;
  v_line jsonb;
  v_draft jsonb;
  v_d public.standalone_invoice_drafts;
  v_invoice uuid;
  v_line_id uuid;
begin
  if p_actor.id is null then
    select m.id into v_me from public.members m where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active';
    if v_me is null or not public.has_permission(p_workspace_id, 'issueInvoices') then
      perform public.refuse('DKN01', null, 'a pass is sold and handed out by whoever issues the invoices');
    end if;
  end if;
  select * into v_e from public.session_entitlements e where e.workspace_id = p_workspace_id and e.request_id = p_request_id;
  -- a replay answers only the same sale: the same holder, the same product, sold. Otherwise a request id seen once
  -- would hand someone else's pass, or another product's, to whoever repeats it.
  if v_e.id is not null and (v_e.member_id is distinct from p_holder or v_e.product_id is distinct from p_product_id
                             or (v_e.source_kind is distinct from 'sale' and not (v_e.source_kind = 'grant' and v_e.grant_reason is null))) then
    perform public.refuse('DKO10', null, 'this request id already holds another sale');
  end if;
  if v_e.id is not null then
    return jsonb_build_object('entitlement_id', v_e.id, 'invoice_id', v_e.source_invoice_id, 'state', v_e.state, 'replayed', true);
  end if;
  v_p := public.session_entitlement_product_for_sale(p_workspace_id, p_product_id, p_holder);
  if v_p.currency is distinct from (select w.currency_code from public.workspaces w where w.id = p_workspace_id) then
    perform public.refuse('DKO07', '{"reason": "currency"}'::jsonb, 'a product is sold in the business''s currency');
  end if;
  if v_credit then
    if not public.has_permission(p_workspace_id, 'manageBilling') then
      perform public.refuse('DKN01', null, 'a sale on credit is decided by whoever manages the billing');
    end if;
    if btrim(p_credit_reason) = '' then
      perform public.refuse('DKO07', '{"reason": "credit_reason"}'::jsonb, 'a sale on credit says why');
    end if;
  end if;
  v_today := public.workspace_today(p_workspace_id);
  if p_start is not null and (v_p.kind <> 'membership' or v_p.price_minor = 0
                              or p_start not in (v_today, (date_trunc('month', v_today) + make_interval(months => 1))::date)) then
    perform public.refuse('DKO07', '{"reason": "subscription_start"}'::jsonb,
                          'a monthly subscription starts today or on the first of the next month');
  end if;
  -- a membership with a price is paid every month, by a client only when its app showed the monthly terms. A client's first
  -- month is due today whatever the terms say, as below
  if v_p.kind = 'membership' and v_p.price_minor > 0 then
    return public.session_subscription_sell(p_workspace_id, p_request_id, p_holder, v_p, coalesce(p_start, v_today),
                                            p_credit_reason, coalesce(p_actor.id, v_me),
                                            case when p_actor.id is not null then v_today end,
                                            p_actor.id is null or coalesce(p_goes_on, false));
  end if;
  if v_p.price_minor = 0 and p_actor.id is null then
    -- to the same people an invoice could name
    perform public.standalone_invoice_subject(p_workspace_id, p_holder);
    insert into public.session_entitlements (workspace_id, member_id, product_id, product, sessions_left, valid_from, valid_until,
                                             state, source_kind, granted_by_member_id, request_id)
    values (p_workspace_id, p_holder, v_p.id, public.session_entitlement_snapshot(v_p), v_p.sessions, v_today,
            v_today + v_p.validity_days - 1, 'active', 'grant', v_me, p_request_id)
    returning * into v_e;
    return jsonb_build_object('entitlement_id', v_e.id, 'invoice_id', null, 'state', v_e.state, 'replayed', false);
  end if;
  v_digits := public.currency_minor_digits(v_p.currency);
  -- one pass: quantity 1 at its price as charged; the service of its catalogue mapping, and that service's VAT rate
  v_line := jsonb_strip_nulls(jsonb_build_object(
    'description', v_p.name, 'quantity', '1',
    'unit_price', trim_scale(v_p.price_minor::numeric / power(10::numeric, v_digits))::text,
    'basis', 'gross', 'supply', 'general', 'sells', 'service', 'base_quantity', '1',
    'unit', jsonb_build_object('code', 'piece', 'label', 'pc', 'un_ece_code', 'H87'),
    'service_id', v_p.catalogue_item_id,
    'vat_rate_id', (select s.vat_rate_id from public.services s
                     where s.workspace_id = p_workspace_id and s.id = v_p.catalogue_item_id)));
  if p_actor.id is null then
    v_draft := public.save_standalone_invoice_draft_v1(p_workspace_id, null, null, p_holder, v_today,
                                                       (select least(d.due_on, v_today + 365)
                                                          from public.invoice_terms_due(p_workspace_id, p_holder, v_today) d), '', '',
                                                       jsonb_build_array(v_line));
    v_invoice := (public.issue_standalone_invoice_v1(p_workspace_id, (v_draft ->> 'draft_id')::uuid,
                                                     (v_draft ->> 'revision')::int, p_request_id) ->> 'invoice_id')::uuid;
  else
    -- the draft and its issue in one step, as the deposit invoice is made: the issuing checks of the core (the
    -- feature, the subject, the essentials) still refuse it, only the caller's issuing right is not asked. Due today
    -- whatever the terms say: the place it is bought for is held for minutes, not for days
    insert into public.standalone_invoice_drafts (workspace_id, subject_member_id, service_date, due_on, lines)
    values (p_workspace_id, p_holder, v_today, v_today, jsonb_build_array(v_line || jsonb_build_object('line_id', gen_random_uuid())))
    returning * into v_d;
    perform pg_advisory_xact_lock(hashtext(p_workspace_id::text));
    v_invoice := public.standalone_invoice_issue_core(p_workspace_id, p_actor, v_d);
    perform public.standalone_invoice_goods_post(p_workspace_id, p_actor.id, v_invoice);
  end if;
  select (i.lines -> 0 -> 'commercial' ->> 'line_id')::uuid into v_line_id from public.invoices i where i.id = v_invoice;
  insert into public.session_entitlements (workspace_id, member_id, product_id, product, sessions_left, valid_from, valid_until,
                                           state, source_kind, source_line_id, source_invoice_id, request_id,
                                           credit_by_member_id, credit_reason)
  values (p_workspace_id, p_holder, v_p.id, public.session_entitlement_snapshot(v_p), v_p.sessions, v_today,
          v_today + v_p.validity_days - 1, case when v_credit then 'active' else 'pending' end, 'sale', v_line_id,
          v_invoice, p_request_id, case when v_credit then v_me end, case when v_credit then btrim(p_credit_reason) end)
  returning * into v_e;
  return jsonb_build_object('entitlement_id', v_e.id, 'invoice_id', v_invoice, 'state', v_e.state, 'replayed', false);
end;
$function$
