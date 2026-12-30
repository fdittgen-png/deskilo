-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.change_counterpart_v1(p_workspace_id uuid, p_id uuid, p_revision integer, p_lines jsonb, p_wanted_on date, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_own record;
  o public.interworkspace_orders;
  v_purchase public.purchase_orders;
  v_change public.interworkspace_changes;
  v_now jsonb;
  v_lines jsonb := '[]';
  v_wish jsonb;
  v_was jsonb;
  v_line public.purchase_order_lines;
  v_unit text;
  e jsonb;
  n int := 0;
begin
  perform public.interworkspace_request(p_request_id);
  perform public.interworkspace_writer(p_workspace_id);
  select * into v_own from public.interworkspace_own(p_workspace_id, p_id);
  o := v_own.found_order;
  if v_own.side <> 'buyer' then raise exception 'unknown order' using errcode = 'DKQ01'; end if;
  select * into v_change from public.interworkspace_changes c where c.order_id = o.id and c.side = 'buyer' and c.request_id = p_request_id;
  if v_change.id is not null then return public.interworkspace_told(p_workspace_id, o.id, v_change.id); end if;
  perform public.interworkspace_open(p_workspace_id, o);
  select * into v_purchase from public.purchase_orders p where p.id = o.purchase_order_id for update;
  if v_purchase.state is null or v_purchase.state not in ('sent', 'partly_received') or v_purchase.closed_at is not null then
    raise exception 'only an order that was sent and is not complete is changed this way' using errcode = 'DKQ20', detail = 'not_open';
  end if;
  if v_purchase.revision is distinct from p_revision then
    raise exception 'the order changed since it was read' using errcode = 'DKQ20', detail = 'stale';
  end if;
  if coalesce(jsonb_typeof(p_lines), '') <> 'array' or jsonb_array_length(p_lines) not between 1 and 100 then
    raise exception 'an order has between 1 and 100 lines' using errcode = 'DKQ06', detail = 'lines';
  end if;
  v_now := public.interworkspace_purchase_terms(v_purchase);
  for e in select x.value from jsonb_array_elements(p_lines) with ordinality x order by x.ordinality loop
    n := n + 1;
    if coalesce(e ->> 'quantity', '') !~ '^[0-9]{1,7}([.][0-9]{1,6})?$' or (e ->> 'quantity')::numeric not between 0.000001 and 1000000 then
      raise exception 'line % has no quantity', n using errcode = 'DKQ06', detail = 'line_' || n || '_quantity';
    end if;
    if e ->> 'id' is not null then
      select x.l into v_was from jsonb_array_elements(v_now -> 'lines') x(l) where x.l ->> 'id' = e ->> 'id';
      if v_was is null or exists (select 1 from jsonb_array_elements(v_lines) x(l) where x.l ->> 'id' = e ->> 'id') then
        raise exception 'line % is not one of the order', n using errcode = 'DKQ06', detail = 'line_' || n || '_id';
      end if;
      v_lines := v_lines || jsonb_build_array(v_was || jsonb_build_object('quantity', trim_scale((e ->> 'quantity')::numeric)::text));
    else
      if char_length(btrim(coalesce(e ->> 'description', ''))) not between 1 and 300 then
        raise exception 'line % says nothing', n using errcode = 'DKQ06', detail = 'line_' || n || '_description';
      end if;
      v_unit := nullif(btrim(e ->> 'unit'), '');
      if not public.unit_is_pickable(p_workspace_id, v_unit, null) then
        raise exception 'line % has an unknown unit', n using errcode = 'DKQ06', detail = 'line_' || n || '_unit';
      end if;
      v_lines := v_lines || jsonb_build_array(jsonb_strip_nulls(jsonb_build_object('id', gen_random_uuid(), 'description', btrim(e ->> 'description'),
        'quantity', trim_scale((e ->> 'quantity')::numeric)::text, 'article_code', nullif(left(btrim(e ->> 'article_code'), 64), ''),
        'variant', (select public.stock_variant_label(f.variant_id) from public.interworkspace_buyer_item(p_workspace_id, v_purchase.supplier_id, e ->> 'article_code') f),
        'unit', case when v_unit is not null then jsonb_build_object('code', v_unit, 'label', coalesce(
          (select u.label from public.workspace_units u where u.workspace_id = p_workspace_id and u.code = v_unit), v_unit)) end)));
    end if;
  end loop;
  -- what can never be written into the order is refused at once, by its line; the guards say the same when it is written
  for v_line in select l.* from public.purchase_order_lines l where l.order_id = v_purchase.id order by l.line_no loop
    select (x.l ->> 'quantity')::numeric into v_line.quantity from (select 1) one left join jsonb_array_elements(v_lines) x(l) on x.l ->> 'id' = v_line.id::text;
    if coalesce(v_line.quantity, 0) < v_line.received_quantity + v_line.rejected_quantity - v_line.replaced_quantity
       or coalesce(v_line.quantity, 0) = 0 and v_line.received_quantity + v_line.rejected_quantity > 0 then
      raise exception 'line % was received', v_line.line_no using errcode = 'DKQ19', detail = 'line_' || v_line.line_no || '_received';
    end if;
    if public.purchase_order_line_bill(v_purchase.id, v_line.line_no) is not null
       and coalesce(v_line.quantity, 0) < (select l.quantity from public.purchase_order_lines l where l.id = v_line.id) then
      raise exception 'line % is billed', v_line.line_no using errcode = 'DKQ19', detail = 'line_' || v_line.line_no || '_billed:'
        || public.purchase_order_line_bill(v_purchase.id, v_line.line_no);
    end if;
  end loop;
  v_wish := jsonb_strip_nulls((v_now - 'net_cents') || jsonb_build_object('lines', v_lines, 'wanted_on', p_wanted_on));
  if v_wish = v_now - 'net_cents' then
    update public.interworkspace_changes c set state = 'superseded', answered_at = public.business_now(p_workspace_id) where c.order_id = o.id and c.side = 'buyer' and c.state = 'pending';
  else
    v_change := public.interworkspace_say(o, 'buyer', 'revise', v_wish || case when (select bool_and(x.l ? 'unit_price_cents') from jsonb_array_elements(v_lines) x(l))
      then jsonb_build_object('net_cents', (select sum(round((x.l ->> 'quantity')::numeric * (x.l ->> 'unit_price_cents')::bigint))::bigint from jsonb_array_elements(v_lines) x(l)))
      else '{}' end, '', v_own.me, p_request_id);
  end if;
  perform public.interworkspace_settle(o.id);
  perform public.interworkspace_take_over(o.id, v_change.id);
  return public.interworkspace_told(p_workspace_id, o.id, v_change.id);
end;
$function$
