-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.purchase_variance(p_purchase_id uuid)
 RETURNS TABLE(agrees boolean, expected_cents bigint)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with bill as (
    select d.id, d.workspace_id, d.currency, o.id as order_id, o.currency as order_currency,
           coalesce((public.setting_value(d.workspace_id, 'purchase.variance_tolerance_percent') #>> '{}')::numeric, 0) as tolerance
      from public.purchase_documents d
      join public.purchase_orders o on o.id = d.purchase_order_id and o.workspace_id = d.workspace_id
     where d.id = p_purchase_id
  ), papers as (
    -- this bill and the approved ones before it, each less its credit notes, before VAT and with it, and how many lines they have
    select b.id = d.id as this, public.purchase_billed_net_cents(b.id) as net, w.gross, w.lines
      from bill d join public.purchase_documents b on b.workspace_id = d.workspace_id and b.purchase_order_id = d.order_id
     cross join lateral (select coalesce(sum(case when k.id = b.id then x.gross_cents else -x.gross_cents end), 0) as gross, count(*) as lines
              from public.purchase_documents k join public.purchase_lines x on x.purchase_id = k.id
             where k.id = b.id or k.original_document_id = b.id and k.kind = 'credit_note' and k.state = 'approved') w
     where b.id = d.id or b.kind = 'bill' and b.state = 'approved'
  ), said as (
    select sum(p.net) filter (where p.this) as net, sum(p.gross) filter (where p.this) as gross, sum(p.lines) as lines,
           coalesce(sum(p.net) filter (where not p.this), 0) as net_before, coalesce(sum(p.gross) filter (where not p.this), 0) as gross_before from papers p
  ), arrived as (
    -- the amount with VAT is one the order names only where every price of what arrived has it
    select case when bool_and(l.price_gross) then sum((public.purchase_order_line_amounts(l, l.received_quantity)).gross) end as gross, count(*) as lines
      from bill d join public.purchase_order_lines l on l.order_id = d.order_id and l.received_quantity > 0
  )
  select d.order_currency = d.currency
           and (abs(s.net - x.net) * 100 <= d.tolerance * x.net
             -- beyond the rounding of each line, the amount before VAT differs because the bill has another rate
             or coalesce(abs(s.gross - x.gross) * 100 <= d.tolerance * x.gross and abs(s.net - x.net) * 100 <= d.tolerance * x.net + 100 * (s.lines + a.lines), false)),
         x.net
    from bill d cross join said s cross join arrived a
   cross join lateral (select greatest(public.purchase_order_expected_cents(d.order_id) - s.net_before, 0)::bigint as net,
                              case when a.gross is not null then greatest(a.gross - s.gross_before, 0) end as gross) x;
$function$
