-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.goods_delivery_source_lines(p_workspace_id uuid, p_source_kind text, p_source_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_lines jsonb;
begin
  if p_source_kind = 'invoice' then
    return (select i.lines from public.invoices i
             where i.id = p_source_id and i.workspace_id = p_workspace_id and i.issued_at is not null and i.voided_at is null);
  elsif p_source_kind = 'quote' then
    -- an accepted quote, until an order that still stands took its place
    select rv.lines into v_lines
      from public.customer_quotes q
      join public.customer_quote_decisions d on d.quote_id = q.id
      join public.customer_quote_revisions rv on rv.id = d.revision_id
     where q.id = p_source_id and q.workspace_id = p_workspace_id and q.status = 'accepted'
       and not exists (select 1 from public.customer_orders o where o.origin_quote_id = q.id and o.status <> 'cancelled');
  elsif p_source_kind = 'order' then
    -- a confirmed or invoiced order delivers the lines of its revision in force
    select rv.lines into v_lines
      from public.customer_orders o
      join public.customer_order_revisions rv on rv.order_id = o.id and rv.status = 'confirmed' and rv.superseded_at is null
     where o.id = p_source_id and o.workspace_id = p_workspace_id and o.status in ('confirmed', 'invoiced')
       and o.order_type <> 'return';
  end if;
  -- a quote's and an order's lines are stored flat and name no lot and no pieces
  return (select jsonb_agg(jsonb_build_object(
            'supply', e ->> 'supply',
            'commercial', jsonb_build_object('line_id', e ->> 'line_id', 'quantity', e ->> 'quantity', 'unit', e -> 'unit'),
            'stock', jsonb_strip_nulls(jsonb_build_object('item_id', e ->> 'item_id', 'variant_id', e ->> 'variant_id'))))
            from jsonb_array_elements(v_lines) e);
end
$function$
