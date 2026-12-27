-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.order_deposit_unpaid_refused(p_order customer_orders)
 RETURNS void
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v record;
begin
  select i.number, public.invoice_still_due_cents(i.id) as due into v
    from public.order_deposits_standing(p_order.id, p_order.origin_quote_id) d join public.invoices i on i.id = d.invoice_id
   where d.payment_ledger_id is null and public.invoice_settled_cents(i.id) < i.total_cents
     and public.invoice_still_due_cents(i.id) > 0
   order by d.asked_at limit 1;
  if v.number is not null then
    perform public.refuse('DKQ23', jsonb_build_object('number', v.number, 'due_minor', v.due), 'a deposit asked on this order is unpaid');
  end if;
end
$function$
