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
  -- a deposit in a collective invoice is unpaid until that one is paid: the number is the one the money is recorded on
  select coalesce(s.collector_number, i.number) as number, x.due, public.invoice_collective_json(i.id) as collective into v
    from public.order_deposits_standing(p_order.id, p_order.origin_quote_id) d join public.invoices i on i.id = d.invoice_id
   cross join lateral public.invoice_standing(i.id) s
   cross join lateral (select case when s.collector_id is null then public.invoice_still_due_cents(i.id) else s.open end as due) x
   where x.due > 0 -- a rest that was given up holds nothing
   order by d.asked_at limit 1;
  if v.number is not null then
    perform public.refuse('DKQ23', jsonb_strip_nulls(jsonb_build_object('number', v.number, 'due_minor', v.due, 'collective', v.collective)),
      'a deposit of this order is unpaid');
  end if;
end
$function$
