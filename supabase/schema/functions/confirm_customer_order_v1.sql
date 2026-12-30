-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.confirm_customer_order_v1(p_workspace_id uuid, p_order_id uuid, p_revision integer, p_expected_version integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_actor public.members;
  v_o public.customer_orders;
  v_rev public.customer_order_revisions;
  v_dry jsonb;
  v_frozen jsonb;
  v_abroad jsonb; -- the answer of today for the goods
  v_currency text;
begin
  v_actor := public.customer_order_actor(p_workspace_id);
  perform public.interworkspace_hold(p_workspace_id, p_order_id, null);
  select * into v_o from public.customer_orders
   where id = p_order_id and workspace_id = p_workspace_id for update;
  if v_o.id is null then raise exception 'unknown order' using errcode = 'DKQ01'; end if;
  select * into v_rev from public.customer_order_revisions r
   where r.order_id = v_o.id and r.revision = p_revision for update;
  if v_rev.id is null then raise exception 'unknown revision' using errcode = 'DKQ01'; end if;
  if v_rev.status = 'confirmed' then
    return jsonb_build_object('order_id', v_o.id, 'reference', v_o.reference,
                              'revision', v_rev.revision, 'replayed', true);
  end if;
  if v_o.status not in ('draft', 'confirmed') then
    raise exception 'this order can no longer be confirmed' using errcode = 'DKQ03';
  end if;
  if v_rev.draft_version is distinct from p_expected_version then
    raise exception 'the draft changed since it was read' using errcode = 'DKQ02';
  end if;
  perform public.document_lines_complete(p_workspace_id, v_rev.lines);
  if v_o.order_type = 'return' then
    perform public.customer_order_return_check(p_workspace_id, v_o, v_rev.lines);
  end if;
  perform public.customer_order_discount_check(p_workspace_id, v_o.id, v_rev.header);
  perform public.document_prices_current(p_workspace_id, v_o.subject_member_id, v_rev.lines, v_rev.ordered_on,
                                         v_rev.header ->> 'currency', v_o.returns_order_id::text, v_o.id,
                                         (v_rev.header ->> 'discount_percent')::numeric);
  v_abroad := public.document_goods_abroad(p_workspace_id, v_o.subject_member_id, v_rev.header, v_rev.lines, null, v_o.id);
  v_dry := public.customer_quote_dry_run(p_workspace_id, v_actor, v_o.subject_member_id,
                                         v_rev.lines, v_rev.ordered_on,
                                         -- a return takes the VAT rule of the order it returns
                                         case when v_o.order_type = 'return' then public.goods_rule_kept(v_abroad, (
                                                select r.frozen from public.customer_order_revisions r
                                                 where r.order_id = v_o.returns_order_id and r.status = 'confirmed' and r.superseded_at is null))
                                              else v_abroad end);
  if jsonb_array_length(v_dry -> 'missing') > 0 then
    raise exception 'the order is not complete' using errcode = 'DKQ06',
      detail = array_to_string(array(select jsonb_array_elements_text(v_dry -> 'missing')), ',');
  end if;
  if v_o.status = 'confirmed' and public.order_deposits_standing_minor(v_o) > (v_dry #>> '{result,total_cents}')::bigint then
    raise exception 'more was invoiced in advance than the changed order costs: credit the difference first' using errcode = 'DKQ16',
      detail = 'advance,' || (public.order_deposits_standing_minor(v_o) - (v_dry #>> '{result,total_cents}')::bigint)::text;
  end if;
  if v_o.order_type <> 'return' and public.document_delivery_address_missing(v_rev.header, v_rev.lines)
     and public.feature_effective(p_workspace_id, 'goodsDelivery') is true then
    raise exception 'the goods are delivered and the order says no address' using errcode = 'DKQ15',
      detail = 'delivery_address';
  end if;
  if v_o.reference is null then
    update public.customer_orders
       set reference = public.next_document_number(p_workspace_id, 'order')
     where id = v_o.id returning * into v_o;
  end if;
  -- the totals are priced in the business's currency: an order stated in another one is not confirmed, so the
  -- frozen totals are always in the order's currency. A draft saved before the currency was stated is in the one the
  -- order was confirmed in, else the business's.
  v_currency := coalesce(v_rev.header ->> 'currency',
    (select public.customer_order_revision_currency(r) from public.customer_order_revisions r
      where r.order_id = v_o.id and r.status = 'confirmed' order by r.revision desc limit 1),
    (select w.currency_code from public.workspaces w where w.id = p_workspace_id));
  if v_currency is distinct from (v_dry #>> '{result,currency}') then
    raise exception 'the order is in another currency than the business prices in' using errcode = 'DKQ06',
      detail = 'currency';
  end if;
  v_rev.header := v_rev.header || jsonb_build_object('currency', v_currency);
  v_frozen := jsonb_build_object(
    'reference', v_o.reference, 'revision', v_rev.revision, 'subject_id', v_o.subject_member_id,
    'ordered_on', v_rev.ordered_on, 'requested_on', v_rev.requested_on,
    'buyer_reference', v_rev.buyer_reference, 'notes', v_rev.notes,
    'lines_input', v_rev.lines,
    'header', v_rev.header,
    'lines', v_dry #> '{result,lines}',
    'totals', jsonb_build_object('total_cents', v_dry #> '{result,total_cents}',
                                 'currency', v_dry #> '{result,currency}',
                                 'vat_totals', v_dry #> '{result,vat_totals}'))
    || case when public.customer_item_codes_on(p_workspace_id)
            then jsonb_build_object('line_customer_code',
                                    public.document_lines_customer_code(p_workspace_id, v_o.subject_member_id, v_rev.lines))
            else '{}'::jsonb end
    || case when public.feature_effective(p_workspace_id, 'goodsDelivery') is true and v_o.order_type <> 'return'
            then jsonb_build_object('line_tracking', public.document_lines_tracking(p_workspace_id, v_rev.lines))
            else '{}'::jsonb end;
  update public.customer_order_revisions r
     set superseded_at = public.business_now(p_workspace_id)
   where r.order_id = v_o.id and r.status = 'confirmed' and r.superseded_at is null;
  update public.customer_order_revisions set
    status = 'confirmed', frozen = v_frozen, header = v_rev.header,
    confirmed_at = public.business_now(p_workspace_id), confirmed_by_member_id = v_actor.id,
    content_digest = encode(sha256(convert_to(v_frozen::text, 'UTF8')), 'hex')
   where id = v_rev.id returning * into v_rev;
  update public.customer_orders set status = 'confirmed' where id = v_o.id;
  -- the ship days of lines the confirmed revision no longer has are gone; the order's own day stays
  delete from public.customer_order_ship_dates s
   where s.order_id = v_o.id and s.line_id <> ''
     and not exists (select 1 from jsonb_array_elements(v_rev.lines) e where e ->> 'line_id' = s.line_id);
  return jsonb_build_object('order_id', v_o.id, 'reference', v_o.reference,
                            'revision', v_rev.revision, 'digest', v_rev.content_digest, 'replayed', false);
end;
$function$
