-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.customer_order_rest_worked(p_actor members, p_order customer_orders, p_rev customer_order_revisions)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_lines jsonb;
  v_dry jsonb;
begin
  select jsonb_agg(case when g.line_id is null then x.e
                        else x.e || jsonb_build_object('quantity',
                               trim_scale((x.e ->> 'quantity')::numeric - g.quantity_left)::text) end order by x.pos)
    into v_lines
    from jsonb_array_elements(p_rev.lines) with ordinality x (e, pos)
    left join public.order_goods_left(p_order.id) g on g.line_id = x.e ->> 'line_id'
   where g.line_id is null or (x.e ->> 'quantity')::numeric > g.quantity_left;
  v_lines := public.order_charges_reshared(p_order.workspace_id, p_order.subject_member_id, v_lines,
                                           public.customer_order_revision_currency(p_rev), p_rev.ordered_on);
  -- the total of what was delivered, worked out as a confirmation does; the prices are the order's own
  v_dry := public.customer_quote_dry_run(p_order.workspace_id, p_actor, p_order.subject_member_id, v_lines, p_rev.ordered_on,
    -- what was delivered keeps the VAT rule the order was confirmed with; an invoice asks about the customer again
    public.goods_rule_kept(public.document_goods_abroad(p_order.workspace_id, p_order.subject_member_id, p_rev.header, v_lines, null, p_order.id),
                           p_rev.frozen));
  if jsonb_array_length(v_dry -> 'missing') > 0 then
    raise exception 'the order is not complete' using errcode = 'DKQ06',
      detail = array_to_string(array(select jsonb_array_elements_text(v_dry -> 'missing')), ',');
  end if;
  if public.customer_order_revision_currency(p_rev) is distinct from (v_dry #>> '{result,currency}') then
    raise exception 'the order is in another currency than the business prices in' using errcode = 'DKQ06', detail = 'currency';
  end if;
  return v_dry || jsonb_build_object('lines', v_lines);
end;
$function$
