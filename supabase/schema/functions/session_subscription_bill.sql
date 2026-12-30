-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_subscription_bill(p_sub session_subscriptions, p_period text)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_start date := to_date(p_period || '-01', 'YYYY-MM-DD');
  v_end date := (to_date(p_period || '-01', 'YYYY-MM-DD') + make_interval(months => 1))::date - 1;
  v_actor public.members;
  v_draft public.standalone_invoice_drafts;
  v_digits int;
  v_line_id uuid := gen_random_uuid();
  v_invoice uuid;
  v_e uuid;
begin
  if exists (select 1 from public.session_subscription_periods p where p.subscription_id = p_sub.id and p.period = p_period) then
    return false;
  end if;
  select * into v_actor from public.members m where m.workspace_id = p_sub.workspace_id and m.id = p_sub.opened_by_member_id;
  v_digits := public.currency_minor_digits(p_sub.product ->> 'currency');
  insert into public.standalone_invoice_drafts (workspace_id, subject_member_id, service_date, due_on, lines)
  values (p_sub.workspace_id, p_sub.member_id, v_start, greatest(v_start,
          (select least(d.due_on, public.workspace_today(p_sub.workspace_id) + 365)
             from public.invoice_terms_due(p_sub.workspace_id, p_sub.member_id, public.workspace_today(p_sub.workspace_id)) d)),
          jsonb_build_array(jsonb_build_object(
    'line_id', v_line_id, 'description', (p_sub.product ->> 'name') || ' ' || p_period, 'quantity', '1',
    'unit_price', trim_scale((p_sub.product ->> 'price_minor')::numeric / power(10::numeric, v_digits))::text,
    'basis', 'gross', 'supply', 'general', 'sells', 'service', 'base_quantity', '1',
    'unit', jsonb_build_object('code', 'month', 'label', 'mo', 'un_ece_code', 'MON'))))
  returning * into v_draft;
  v_invoice := public.standalone_invoice_issue_core(p_sub.workspace_id, v_actor, v_draft);
  insert into public.session_entitlements (workspace_id, member_id, product_id, product, sessions_left, valid_from, valid_until,
                                           state, source_kind, source_line_id, source_invoice_id, credit_by_member_id, credit_reason)
  values (p_sub.workspace_id, p_sub.member_id, p_sub.product_id, p_sub.product - 'price_minor' - 'currency', null, v_start,
          v_end, case when p_sub.credit_by_member_id is null then 'pending' else 'active' end, 'sale',
          (select (i.lines -> 0 -> 'commercial' ->> 'line_id')::uuid from public.invoices i where i.id = v_invoice), v_invoice,
          p_sub.credit_by_member_id, p_sub.credit_reason)
  returning id into v_e;
  insert into public.session_subscription_periods (workspace_id, subscription_id, period, invoice_id, entitlement_id)
  values (p_sub.workspace_id, p_sub.id, p_period, v_invoice, v_e);
  return true;
end;
$function$
