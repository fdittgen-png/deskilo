-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_entitlement_sell_v1(p_workspace_id uuid, p_request_id uuid, p_holder uuid, p_product_id uuid, p_policy text, p_reason text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_e public.session_entitlements;
  v_p public.session_entitlement_products;
  v_policy text := coalesce(nullif(p_policy, ''), 'settled');
  v_me uuid;
  v_today date;
  v_digits int;
  v_line jsonb;
  v_draft jsonb;
  v_invoice uuid;
  v_line_id uuid;
begin
  if char_length(btrim(coalesce(p_reason, ''))) > 200 then
    perform public.refuse('DKO07', '{"reason": "reason_too_long"}'::jsonb, 'a reason is at most 200 characters');
  end if;
  if p_request_id is null or v_policy not in ('settled', 'credit') then
    perform public.refuse('DKO07', '{"reason": "sale_shape"}'::jsonb, 'a sale names its request and its policy');
  end if;
  select * into v_e from public.session_entitlements e where e.workspace_id = p_workspace_id and e.request_id = p_request_id;
  if v_e.id is not null then
    return jsonb_build_object('entitlement_id', v_e.id, 'invoice_id', v_e.source_invoice_id, 'state', v_e.state, 'replayed', true);
  end if;
  v_p := public.session_entitlement_product_for_sale(p_workspace_id, p_product_id, p_holder);
  if v_p.currency is distinct from (select w.currency_code from public.workspaces w where w.id = p_workspace_id) then
    perform public.refuse('DKO07', '{"reason": "currency"}'::jsonb, 'a product is sold in the business''s currency');
  end if;
  if v_policy = 'credit' then
    if not public.has_permission(p_workspace_id, 'manageBilling') then
      perform public.refuse('DKN01', null, 'a sale on credit is decided by whoever manages the billing');
    end if;
    if btrim(coalesce(p_reason, '')) = '' then
      perform public.refuse('DKO07', '{"reason": "credit_reason"}'::jsonb, 'a sale on credit says why');
    end if;
  end if;
  select m.id into v_me from public.members m where m.workspace_id = p_workspace_id and m.user_id = auth.uid();
  v_today := public.workspace_today(p_workspace_id);
  v_digits := public.currency_minor_digits(v_p.currency);
  -- one pass: quantity 1 at its price as charged; the service of its catalogue mapping, and that service's VAT rate
  v_line := jsonb_strip_nulls(jsonb_build_object(
    'description', v_p.name, 'quantity', '1',
    'unit_price', trim_scale(v_p.price_minor::numeric / power(10::numeric, v_digits))::text,
    'basis', 'gross', 'supply', 'general', 'base_quantity', '1',
    'unit', jsonb_build_object('code', 'piece', 'label', 'pc', 'un_ece_code', 'H87'),
    'service_id', v_p.catalogue_item_id,
    'vat_rate_id', (select s.vat_rate_id from public.services s
                     where s.workspace_id = p_workspace_id and s.id = v_p.catalogue_item_id)));
  v_draft := public.save_standalone_invoice_draft_v1(p_workspace_id, null, null, p_holder, v_today, v_today, '', '',
                                                     jsonb_build_array(v_line));
  v_invoice := (public.issue_standalone_invoice_v1(p_workspace_id, (v_draft ->> 'draft_id')::uuid,
                                                   (v_draft ->> 'revision')::int, p_request_id) ->> 'invoice_id')::uuid;
  select (i.lines -> 0 -> 'commercial' ->> 'line_id')::uuid into v_line_id from public.invoices i where i.id = v_invoice;
  insert into public.session_entitlements (workspace_id, member_id, product_id, product, sessions_left, valid_from, valid_until,
                                           state, source_kind, source_line_id, source_invoice_id, request_id,
                                           credit_by_member_id, credit_reason)
  values (p_workspace_id, p_holder, v_p.id, public.session_entitlement_snapshot(v_p), v_p.sessions, v_today,
          v_today + v_p.validity_days - 1, case when v_policy = 'credit' then 'active' else 'pending' end, 'sale', v_line_id,
          v_invoice, p_request_id, case when v_policy = 'credit' then v_me end,
          case when v_policy = 'credit' then btrim(p_reason) end)
  returning * into v_e;
  return jsonb_build_object('entitlement_id', v_e.id, 'invoice_id', v_invoice, 'state', v_e.state, 'replayed', false);
end;
$function$
