-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.interworkspace_into_sales_draft(p_order interworkspace_orders, p_actor uuid, p_terms jsonb, p_request_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_sale public.customer_orders;
  v_rev public.customer_order_revisions;
  v_wanted date := (p_terms ->> 'wanted_on')::date;
  v_now jsonb;
  v_lines jsonb;
begin
  select * into v_sale from public.customer_orders o where o.id = p_order.sales_order_id for update;
  if v_sale.id is null then
    raise exception 'the seller has not made its order yet' using errcode = 'DKQ20', detail = 'no_order';
  end if;
  if exists (select 1 from public.customer_order_revisions r where r.order_id = v_sale.id and r.status = 'draft') then
    raise exception 'a change of the order is open: confirm or discard it first' using errcode = 'DKQ20', detail = 'draft_open';
  end if;
  if v_sale.status <> 'confirmed' or v_sale.closed_at is not null then
    raise exception 'the order takes no change any more' using errcode = 'DKQ20', detail = 'not_open';
  end if;
  if p_terms ->> 'currency' is distinct from (select public.customer_order_revision_currency(r) from public.customer_order_revisions r
       where r.order_id = v_sale.id and r.status = 'confirmed' order by r.revision desc limit 1) then
    raise exception 'the two orders are not in the same currency' using errcode = 'DKQ19', detail = 'currency';
  end if;
  v_now := (select f.terms from public.interworkspace_firm(p_order, 'seller') f);
  perform public.amend_customer_order_core(v_sale.workspace_id, p_actor, v_sale.id);
  select * into v_rev from public.customer_order_revisions r where r.order_id = v_sale.id and r.status = 'draft';
  -- a confirmed line without a price in whole cents has no terms to compare: its words and its id still tell it
  v_now := coalesce(v_now, jsonb_build_object('lines', (select jsonb_agg(e || jsonb_build_object('id', e -> 'line_id')) from jsonb_array_elements(v_rev.lines) e)));
  select jsonb_agg(case when own.e is null then public.interworkspace_sales_line(v_sale.workspace_id, v_sale.subject_member_id, w.e)
      when not another.variant and public.interworkspace_same_text(x.sale, w.e) and (w.e ->> 'unit_price_cents' is null or public.interworkspace_same_price(w.e, x.sale || jsonb_build_object('quantity', w.e -> 'quantity')))
        then own.e || jsonb_build_object('quantity', w.e -> 'quantity')
      -- the price is chosen by the rate the line keeps, not by the one of the item
      else (select m.line || public.interworkspace_sales_price(v_sale.workspace_id, v_sale.subject_member_id, m.line, w.e) from (select public.interworkspace_sales_line(v_sale.workspace_id, v_sale.subject_member_id, w.e)
        || (select coalesce(jsonb_object_agg(o.key, o.value), '{}') from jsonb_each(own.e) o where o.key in ('line_id', 'supply', 'item_id', 'variant_id', 'service_id', 'vat_rate_id') and not (another.variant and o.key = 'variant_id')) as line) m) end order by w.i)
    into v_lines
    from jsonb_array_elements(p_terms -> 'lines') with ordinality w(e, i)
    left join public.interworkspace_paired(p_order.line_matches, v_now, p_terms) x on x.purchase ->> 'id' = w.e ->> 'id'
    left join jsonb_array_elements(v_rev.lines) own(e) on own.e ->> 'line_id' = x.sale ->> 'id'
    left join lateral (select f.item_id, f.variant_id from public.interworkspace_seller_item(v_sale.workspace_id, v_sale.subject_member_id, w.e ->> 'article_code') f
         where f.variant_id is not null and not w.e ? 'code_of_item') named on true
    -- a variant no code names is the one of the line when the line calls it so, in its name or its text; else a person chooses
   cross join lateral (select case when named.variant_id is not null
        then named.item_id::text = own.e ->> 'item_id' and named.variant_id::text is distinct from own.e ->> 'variant_id'
        else own.e ->> 'variant_id' is not null and coalesce(w.e ->> 'variant', '') <> ''
          and w.e ->> 'variant' is distinct from public.stock_variant_label((own.e ->> 'variant_id')::uuid)
          and position(w.e ->> 'variant' in own.e ->> 'description') = 0 end is true as variant) another;
  perform public.save_customer_order_draft_core(v_sale.workspace_id, p_actor, v_sale.id, v_rev.draft_version, v_sale.subject_member_id, v_rev.ordered_on,
    case when v_wanted between v_rev.ordered_on and v_rev.ordered_on + 366 then v_wanted end, v_rev.buyer_reference, v_rev.notes, v_lines, null, null, p_request_id);
end;
$function$
