-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
--
-- The receipts say of each corrected line how much of its goods was taken back already. The app added up the movements of the stock by
-- two columns no signed-in person may read, so the server refused the question and the page offered the whole quantity again. And a
-- movement counts in the unit of the stock: a box that came back is six pieces there, and a composed item comes back as its parts.
-- The server now answers in the unit of the line, by the sums counter_goods_return_v1 refuses by. No column is opened.

-- Per goods line of the corrections asked for, what was taken back at the counter; a line nothing came back of is not named.
-- Somebody who may not see the stock is told nothing, without an error: the receipts are theirs to read all the same.
create function public.counter_goods_taken_back_v1(p_workspace_id uuid, p_correction_ids uuid[]) returns jsonb
language plpgsql stable security definer set search_path = public as $fn$
begin
  if auth.uid() is null or public.mcp_is_delegated() or not public.is_member_of(p_workspace_id)
     or not (public.has_permission(p_workspace_id, 'issueInvoices') or public.has_permission(p_workspace_id, 'viewFinances')) then
    raise exception 'not allowed to read the receipts' using errcode = 'DKN01';
  end if;
  if cardinality(coalesce(p_correction_ids, array[]::uuid[])) > 500 then
    raise exception 'at most 500 corrections at once' using errcode = 'DKL02';
  end if;
  if not public.feature_effective(p_workspace_id, 'counterReceipts') or not public.feature_effective(p_workspace_id, 'stockManagement')
     or not (public.has_permission(p_workspace_id, 'viewStock') or public.has_permission(p_workspace_id, 'manageStock')) then
    return '[]'::jsonb;
  end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object('line_id', x.line_id, 'quantity', trim_scale(x.back)::text) order by x.line_id)
      from (
        select l.id as line_id,
               case when s.composed then
                 -- its parts have quantities of their own: the return kept what came back in the line's own unit
                 (select sum((w ->> 'quantity')::numeric)
                    from public.stock_returns b, jsonb_array_elements(b.result -> 'sold_lines') w
                   where b.workspace_id = r.workspace_id and b.result ->> 'counter_receipt_id' = r.id::text and w ->> 'line_id' = l.id::text)
               else round(m.back * o.quantity / nullif(s.sold, 0), 6) end as back
          from public.counter_receipts r
          join public.counter_receipt_lines l on l.workspace_id = r.workspace_id and l.receipt_id = r.id
          -- the line of the sale it credits, and what the sale took out of stock for it
          join public.counter_receipt_lines o on o.workspace_id = r.workspace_id and o.receipt_id = r.corrects_receipt_id and o.id = l.corrects_line_id
          cross join lateral (
            select sum(v.quantity) as back from public.stock_movements v
             where v.workspace_id = r.workspace_id and v.counter_receipt_id = r.id and v.counter_line_id = l.id and v.reason = 'return_in') m
          cross join lateral (
            select sum(v.quantity) as sold, bool_or(v.composition_id is not null) as composed from public.stock_movements v
             where v.workspace_id = r.workspace_id and v.counter_receipt_id = o.receipt_id and v.counter_line_id = o.id and v.reason = 'sale') s
         where r.workspace_id = p_workspace_id and r.id = any (p_correction_ids) and r.kind = 'correction' and m.back > 0
      ) x
     where x.back > 0
  ), '[]'::jsonb);
end;
$fn$;
revoke execute on function public.counter_goods_taken_back_v1(uuid, uuid[]) from public, anon;
grant execute on function public.counter_goods_taken_back_v1(uuid, uuid[]) to authenticated;

select public.set_deskilo_schema_version(1594);
