-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_subscription_month(p_sub session_subscriptions, p_period text, p_due date, p_request_id uuid)
 RETURNS session_entitlements
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_start date := to_date(p_period || '-01', 'YYYY-MM-DD');
  v_today date := public.workspace_today(p_sub.workspace_id);
  v_actor public.members;
  v_draft public.standalone_invoice_drafts;
  v_invoice uuid;
  v_renewed boolean;
  v_e public.session_entitlements;
begin
  if exists (select 1 from public.session_subscription_periods p where p.subscription_id = p_sub.id and p.period = p_period) then
    return null;
  end if;
  v_renewed := exists (select 1 from public.session_subscription_periods p
                        where p.subscription_id = p_sub.id and p.period < p_period);
  select * into v_actor from public.members m where m.workspace_id = p_sub.workspace_id and m.id = p_sub.opened_by_member_id;
  insert into public.standalone_invoice_drafts (workspace_id, subject_member_id, service_date, due_on, lines)
  select p_sub.workspace_id, p_sub.member_id, v_start,
         coalesce(p_due, greatest(v_start, (select least(d.due_on, v_today + 365)
                                              from public.invoice_terms_due(p_sub.workspace_id, p_sub.member_id, v_today) d))),
         jsonb_build_array(jsonb_strip_nulls(jsonb_build_object(
           'line_id', gen_random_uuid(), 'description', (p_sub.product ->> 'name') || ' ' || p_period, 'quantity', '1',
           'unit_price', trim_scale((p_sub.product ->> 'price_minor')::numeric
                                    / power(10::numeric, public.currency_minor_digits(p_sub.product ->> 'currency')))::text,
           'basis', 'gross', 'supply', 'general', 'sells', 'service', 'base_quantity', '1',
           'unit', jsonb_build_object('code', 'month', 'label', 'mo', 'un_ece_code', 'MON'),
           -- the service the product stands for and its VAT rate, as the sale of every other pass names them
           'service_id', s.id, 'vat_rate_id', s.vat_rate_id)))
    from public.session_entitlement_products p
    left join public.services s on s.workspace_id = p.workspace_id and s.id = p.catalogue_item_id
   where p.workspace_id = p_sub.workspace_id and p.id = p_sub.product_id
  returning * into v_draft;
  v_invoice := public.standalone_invoice_issue_core(p_sub.workspace_id, v_actor, v_draft);
  insert into public.session_entitlements (workspace_id, member_id, product_id, product, sessions_left, valid_from, valid_until,
                                           state, source_kind, source_line_id, source_invoice_id, credit_by_member_id,
                                           credit_reason, request_id)
  values (p_sub.workspace_id, p_sub.member_id, p_sub.product_id, p_sub.product - 'price_minor' - 'currency', null, v_start,
          (v_start + make_interval(months => 1))::date - 1,
          case when v_renewed or p_sub.credit_by_member_id is not null then 'active' else 'pending' end, 'sale',
          (select (i.lines -> 0 -> 'commercial' ->> 'line_id')::uuid from public.invoices i where i.id = v_invoice), v_invoice,
          p_sub.credit_by_member_id, p_sub.credit_reason, p_request_id)
  returning * into v_e;
  insert into public.session_subscription_periods (workspace_id, subscription_id, period, invoice_id, entitlement_id)
  values (p_sub.workspace_id, p_sub.id, p_period, v_invoice, v_e.id);
  return v_e;
end;
$function$
