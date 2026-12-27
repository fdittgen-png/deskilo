-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.close_customer_order_rest_v1(p_workspace_id uuid, p_order_id uuid, p_revision integer, p_reason text, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_actor public.members;
  v_o public.customer_orders;
  v_rev public.customer_order_revisions;
  v_reason text := btrim(coalesce(p_reason, ''));
  v_left numeric;
  v_ordered numeric;
  v_delivered numeric;
  v_units int;
  v_lines jsonb;
  v_dry jsonb;
  v_over bigint;
  v_frozen jsonb;
begin
  v_actor := public.customer_order_actor(p_workspace_id);
  perform public.interworkspace_hold(p_workspace_id, p_order_id, null);
  if p_request_id is null then
    raise exception 'a request identity is needed' using errcode = 'DKQ06', detail = 'request_id';
  end if;
  if v_reason = '' or char_length(v_reason) > 500 then
    raise exception 'a closed rest says why, in at most 500 characters' using errcode = 'DKQ06', detail = 'reason';
  end if;
  select * into v_o from public.customer_orders
   where id = p_order_id and workspace_id = p_workspace_id for update;
  if v_o.id is null then raise exception 'unknown order' using errcode = 'DKQ01'; end if;
  if v_o.order_type = 'return' then
    raise exception 'a return order delivers no goods' using errcode = 'DKQ11';
  end if;
  if v_o.closed_at is not null then
    -- the same request again answers what the first one did
    if v_o.close_request_id = p_request_id and v_o.close_reason = v_reason and v_o.closed_by_member_id = v_actor.id then
      return jsonb_build_object('order_id', v_o.id, 'revision', v_o.closed_revision,
        'ordered', trim_scale(v_o.closed_ordered)::text, 'delivered', trim_scale(v_o.closed_delivered)::text);
    end if;
    raise exception 'the rest of this order is closed' using errcode = 'DKQ16', detail = 'closed';
  end if;
  if exists (select 1 from public.customer_order_invoicings i where i.order_id = v_o.id) then
    raise exception 'the whole order is invoiced: it keeps its rest' using errcode = 'DKQ16', detail = 'invoiced';
  end if;
  if v_o.status <> 'confirmed' then
    raise exception 'only a confirmed order has a rest to close' using errcode = 'DKQ03';
  end if;
  v_rev := public.customer_order_in_force(v_o.id);
  if v_rev.revision is distinct from p_revision then
    raise exception 'the order changed since it was read' using errcode = 'DKQ02';
  end if;

  -- each goods line with what left of it; a quantity over several units adds up to nothing readable
  select sum(g.quantity_left), sum((e ->> 'quantity')::numeric), sum((e ->> 'quantity')::numeric - g.quantity_left),
         count(distinct coalesce(e #>> '{unit,code}', ''))
    into v_left, v_ordered, v_delivered, v_units
    from jsonb_array_elements(v_rev.lines) e
    join public.order_goods_left(v_o.id) g on g.line_id = e ->> 'line_id';
  if coalesce(v_left, 0) = 0 then
    raise exception 'everything was delivered: there is no rest to close' using errcode = 'DKQ16', detail = 'nothing_left';
  end if;
  if v_delivered = 0 then
    raise exception 'nothing was delivered yet: cancel the order' using errcode = 'DKQ16', detail = 'nothing_delivered';
  end if;
  select jsonb_agg(case when g.line_id is null then x.e
                        else x.e || jsonb_build_object('quantity',
                               trim_scale((x.e ->> 'quantity')::numeric - g.quantity_left)::text) end order by x.pos)
    into v_lines
    from jsonb_array_elements(v_rev.lines) with ordinality x (e, pos)
    left join public.order_goods_left(v_o.id) g on g.line_id = x.e ->> 'line_id'
   where g.line_id is null or (x.e ->> 'quantity')::numeric > g.quantity_left;

  -- the total of what was delivered, worked out as a confirmation does; the prices are the order's own
  v_dry := public.customer_quote_dry_run(p_workspace_id, v_actor, v_o.subject_member_id, v_lines, v_rev.ordered_on);
  if jsonb_array_length(v_dry -> 'missing') > 0 then
    raise exception 'the order is not complete' using errcode = 'DKQ06',
      detail = array_to_string(array(select jsonb_array_elements_text(v_dry -> 'missing')), ',');
  end if;
  if public.customer_order_revision_currency(v_rev) is distinct from (v_dry #>> '{result,currency}') then
    raise exception 'the order is in another currency than the business prices in' using errcode = 'DKQ06',
      detail = 'currency';
  end if;
  v_over := (select coalesce(sum(a.counted_minor), 0) from public.customer_order_advances(v_o) a)
            - (v_dry #>> '{result,total_cents}')::bigint;
  if v_over > 0 then
    raise exception 'more was paid in advance than the delivered goods cost: pay the difference back first'
      using errcode = 'DKQ16', detail = 'advance,' || v_over::text;
  end if;

  v_frozen := v_rev.frozen || jsonb_build_object(
    'revision', v_rev.revision + 1, 'lines_input', v_lines, 'lines', v_dry #> '{result,lines}',
    'totals', jsonb_build_object('total_cents', v_dry #> '{result,total_cents}',
                                 'currency', v_dry #> '{result,currency}',
                                 'vat_totals', v_dry #> '{result,vat_totals}'));
  update public.customer_order_revisions set superseded_at = now() where id = v_rev.id;
  insert into public.customer_order_revisions
    (order_id, workspace_id, revision, ordered_on, requested_on, buyer_reference, notes, lines, payment_term_profile_id,
     header, status, frozen, confirmed_at, confirmed_by_member_id, content_digest)
  values (v_o.id, v_o.workspace_id, v_rev.revision + 1, v_rev.ordered_on, v_rev.requested_on, v_rev.buyer_reference,
          v_rev.notes, v_lines, v_rev.payment_term_profile_id, v_rev.header, 'confirmed', v_frozen, now(), v_actor.id,
          encode(sha256(convert_to(v_frozen::text, 'UTF8')), 'hex'));
  update public.customer_orders
     set closed_at = now(), close_reason = v_reason, closed_by_member_id = v_actor.id,
         closed_revision = v_rev.revision + 1, close_request_id = p_request_id,
         closed_ordered = case when v_units = 1 then v_ordered end,
         closed_delivered = case when v_units = 1 then v_delivered end
   where id = v_o.id;
  return jsonb_build_object('order_id', v_o.id, 'revision', v_rev.revision + 1,
    'ordered', case when v_units = 1 then trim_scale(v_ordered)::text end,
    'delivered', case when v_units = 1 then trim_scale(v_delivered)::text end);
end;
$function$
