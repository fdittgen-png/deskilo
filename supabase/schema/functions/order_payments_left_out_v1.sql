-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.order_payments_left_out_v1(p_workspace_id uuid, p_start date, p_end date)
 RETURNS TABLE(order_id uuid, order_reference text, payment_id uuid, customer text, day date, amount_cents bigint, currency text, reason text, missing text[], earlier boolean)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
#variable_conflict use_column
begin
  perform public.command_actor(p_workspace_id, 'viewFinances', null, 'you may not read the books');
  if p_start is null or p_end is null or p_end < p_start then
    raise exception 'a period runs from a day to a later one' using errcode = 'DKN02', detail = 'period';
  end if;
  return query
    select o.id, o.reference, a.payment_id, public.billing_customer_name(o.subject_member_id), le.occurred_on, a.left_minor, w.currency_code,
           coalesce(public.order_deposit_none_reason(w.id, le.occurred_on),
                    case when a.left_minor < le.amount_cents then 'part_used' when p.deposit_missing is not null then 'missing' else 'not_made' end),
           string_to_array(p.deposit_missing, ','), le.occurred_on < p_start
      from public.customer_orders o
      join public.workspaces w on w.id = o.workspace_id
     cross join lateral public.customer_order_advances(o) a
      join public.customer_order_payments p on p.event_id = a.event_id
      join public.ledger_entries le on le.id = a.payment_id
     where o.workspace_id = p_workspace_id and o.status = 'confirmed' and o.order_type <> 'return'
       and not exists (select 1 from public.customer_order_invoicings i where i.order_id = o.id)
       and a.left_minor > 0 and le.occurred_on <= p_end
       and public.workspace_charges_vat_on(w.id, le.occurred_on)
       and public.issuing_gate_on(w.country_code, public.workspace_today(w.id)) ->> 'tax_system' is distinct from 'sales_tax'
     order by le.occurred_on, public.document_number_key(o.reference) collate "C", o.reference, a.payment_id;
end
$function$
