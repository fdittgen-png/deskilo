-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.order_backlog_v1(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not public.customer_orders_readable(p_workspace_id) then
    raise exception 'reading orders needs the right to issue or read finances' using errcode = 'DKN01';
  end if;
  if public.feature_effective(p_workspace_id, 'goodsDelivery') is not true then
    raise exception 'goods deliveries are not switched on in this business' using errcode = 'DKJ01';
  end if;
  return coalesce((
    select jsonb_agg(d.line || jsonb_build_object(
             'order_id', o.id, 'reference', o.reference, 'status', o.status, 'subject_id', o.subject_member_id,
             'line_number', public.document_line_numbers(r.lines) -> (x.e ->> 'line_id'),
             'description', x.e ->> 'description', 'unit', x.e -> 'unit', 'item_id', x.e ->> 'item_id',
             'requested_on', day.wanted)
           order by day.wanted nulls last, o.created_datetime, o.id, x.pos)
      from public.customer_orders o
      join public.customer_order_revisions r on r.order_id = o.id and r.status = 'confirmed' and r.superseded_at is null
     cross join lateral jsonb_array_elements(public.customer_order_delivery(o) -> 'lines') d (line)
     cross join lateral jsonb_array_elements(r.lines) with ordinality x (e, pos)
     cross join lateral (select coalesce(r.requested_on, public.document_day(x.e ->> 'requested_on')) as wanted) day
     where o.workspace_id = p_workspace_id and o.status in ('confirmed', 'invoiced')
       and x.e ->> 'line_id' = d.line ->> 'line_id' and (d.line ->> 'left')::numeric > 0), '[]'::jsonb);
end;
$function$
