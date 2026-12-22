-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.customer_order_currency_set(p_workspace_id uuid, p_order customer_orders, p_rev customer_order_revisions)
 RETURNS customer_order_revisions
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  v_business text;
  v_fixed text;
  v_currency text;
  v_rev public.customer_order_revisions := p_rev;
begin
  select w.currency_code into v_business from public.workspaces w where w.id = p_workspace_id;
  -- the currency the order was confirmed in: its newest confirmed revision's, null while it never was
  select public.customer_order_revision_currency(r) into v_fixed
    from public.customer_order_revisions r
   where r.order_id = p_order.id and r.status = 'confirmed'
   order by r.revision desc limit 1;
  -- an order never confirmed is priced in no currency yet: it follows the business's, whatever its draft held or the
  -- save sent, so a draft saved before the business changed its currency is not stuck in the old one
  v_currency := case when v_fixed is null then v_business else coalesce(p_rev.header ->> 'currency', v_fixed) end;
  if v_fixed is not null and v_currency <> v_fixed then
    raise exception 'an order keeps its currency once it was confirmed' using errcode = 'DKQ03', detail = 'currency';
  end if;
  -- the currency the order was confirmed in stays allowed after the business's changed: an amendment must still be
  -- saved in it
  if v_currency <> v_business and v_currency is distinct from v_fixed then
    raise exception 'an order is in the business''s currency' using errcode = 'DKQ06', detail = 'currency';
  end if;
  if (p_rev.header ->> 'currency') is distinct from v_currency then
    update public.customer_order_revisions
       set header = header || jsonb_build_object('currency', v_currency)
     where id = p_rev.id returning * into v_rev;
  end if;
  return v_rev;
end;
$function$
