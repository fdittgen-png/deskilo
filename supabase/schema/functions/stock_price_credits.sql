-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_price_credits(p_order_id uuid, p_item_id uuid)
 RETURNS TABLE(credit_id uuid, credited_cents numeric, lowers_cents numeric, base_cents numeric)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with ordered as (
    select sum(l.quantity * l.unit_price_cents * 100 / (100 + case when l.price_gross then l.vat_rate_percent else 0 end))
             / nullif(case when bool_and(f.num is not null) then sum(l.quantity * f.num / f.den) end, 0) as price,
           bool_and(public.stock_order_price_net(l.id)) as net, h.currency, h.workspace_id, s.id as item_id, s.inventory_unit
      from public.purchase_order_lines l
      join public.purchase_orders h on h.id = l.order_id
      join public.services s on s.id = l.service_id
      left join lateral public.stock_unit_factor(s.id, coalesce(nullif(l.unit, ''), s.inventory_unit)) f on true
     where l.order_id = p_order_id and l.service_id = p_item_id
     group by h.currency, h.workspace_id, s.id, s.inventory_unit
  ), papers as (
    select d.id, d.kind = 'bill' as bill, coalesce(d.decided_at, coalesce(d.happened_at, d.created_datetime)) as decided, x.price_only,
           case when o.net then coalesce(x.net_cents, x.gross_cents - coalesce(x.tax_cents, 0))
                else x.gross_cents - coalesce(x.recoverable_tax_cents, 0) end as amount,
           x.quantity * f.num / f.den as pieces
      from ordered o
      join public.purchase_documents b on b.workspace_id = o.workspace_id and b.purchase_order_id = p_order_id and b.kind = 'bill'
       and b.state = 'approved' and b.currency = o.currency
      join public.purchase_documents d on d.workspace_id = b.workspace_id and d.state = 'approved'
       and (d.id = b.id or d.original_document_id = b.id and d.kind = 'credit_note')
      join public.purchase_lines x on x.purchase_id = d.id and x.service_id = o.item_id and x.recognition_kind not in ('prepayment', 'deposit')
      left join lateral public.stock_unit_factor(o.item_id, coalesce(nullif(x.unit, ''), o.inventory_unit)) f on true
  ), charged as (
    -- what was billed less what was given back by the piece; unknown where a unit does not convert
    select sum(case when p.bill then p.amount when p.price_only then 0 else -p.amount end) as amount,
           case when bool_and(p.pieces is not null) then sum(case when p.bill then p.pieces else -p.pieces end) end as pieces,
           coalesce(sum(p.pieces) filter (where not p.bill), 0) as returned
      from papers p
  ), notes as (
    select p.id, sum(p.amount) as amount, sum(sum(p.amount)) over (order by min(p.decided), p.id) as upto
      from papers p where p.price_only group by p.id
  ), arrived as (
    select coalesce(sum(a.inventory_quantity), 0) as pieces
      from public.stock_receipt_allocations a join public.purchase_order_lines l on l.id = a.order_line_id
     where l.order_id = p_order_id and a.item_id = p_item_id
  )
  select n.id, n.amount,
         least(greatest(o.price * c.pieces - c.amount + n.upto, 0), n.upto)
           - least(greatest(o.price * c.pieces - c.amount + n.upto - n.amount, 0), n.upto - n.amount),
         o.price * greatest(c.pieces, a.pieces - c.returned)
    from notes n cross join ordered o cross join charged c cross join arrived a
   where o.price > 0 and c.pieces > 0;
$function$
