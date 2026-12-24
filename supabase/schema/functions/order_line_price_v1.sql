-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.order_line_price_v1(p_workspace_id uuid, p_member_id uuid, p_item_id uuid, p_variant_id uuid, p_unit text, p_quantity numeric, p_on_date date, p_currency text, p_discount_percent numeric DEFAULT NULL::numeric)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  -- either document's writer may ask; without sales orders the quotes' own switch decides
  if public.feature_effective(p_workspace_id, 'salesOrders') then
    perform public.customer_order_actor(p_workspace_id);
  elsif public.feature_effective(p_workspace_id, 'customerQuotes') is not true
        and public.feature_effective(p_workspace_id, 'standaloneInvoicing') then
    -- a business that writes invoices only: whoever may issue them, by the rule the invoice's own save uses
    if auth.uid() is null then raise exception 'only the issuer of the business prices an invoice line' using errcode = 'DKN01'; end if;
    if public.mcp_is_delegated() then
      raise exception 'invoice lines are priced in the app, not by an assistant' using errcode = 'DKQ07';
    end if;
    perform public.issuing_member(p_workspace_id);
  else
    perform public.customer_quote_actor(p_workspace_id);
  end if;
  if p_member_id is not null and not exists (
       select 1 from public.members m where m.id = p_member_id and m.workspace_id = p_workspace_id) then
    raise exception 'the customer is not of this business' using errcode = 'DKQ06', detail = 'member_id';
  end if;
  if p_discount_percent < 0 or p_discount_percent > 100 or p_discount_percent <> round(p_discount_percent, 2) then
    raise exception 'a discount is a percentage with at most two decimals' using errcode = 'DKQ06', detail = 'discount_percent';
  end if;
  return public.order_line_price(p_workspace_id, p_member_id, p_item_id, p_variant_id, p_unit,
    coalesce(p_on_date, public.workspace_today(p_workspace_id)), p_currency, p_discount_percent);
end
$function$
