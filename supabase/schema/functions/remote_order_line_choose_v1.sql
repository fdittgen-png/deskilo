-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.remote_order_line_choose_v1(p_sales_order_id uuid, p_line_id text, p_choice text, p_item_id uuid DEFAULT NULL::uuid, p_variant_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  r public.remote_orders := public.remote_order_to_answer(p_sales_order_id);
  v_me uuid := (public.customer_order_actor(r.workspace_id)).id;
  v_sale public.customer_orders;
  v_rev public.customer_order_revisions;
  v_customer uuid := (select l.member_id from public.remote_business_links l where l.link_id = r.link_id);
  v_line jsonb;
  v_item public.services;
  v_problem text;
begin
  select * into v_item from public.services s where s.workspace_id = r.workspace_id and s.id = p_item_id and s.active;
  select e into v_line from jsonb_array_elements(r.terms -> 'lines') e where e ->> 'id' = p_line_id;
  v_problem := case when p_choice is null or p_choice not in ('item', 'as_written') then 'choice'
    when not exists (select 1 from jsonb_array_elements(r.lines) e where e ->> 'id' = p_line_id and jsonb_array_length(e -> 'why') > 0) then 'line'
    when p_choice = 'as_written' then case when p_item_id is not null or p_variant_id is not null then 'choice' end
    when v_item.id is null then 'item'
    when p_variant_id is null and public.item_has_variants(v_item.id) then 'variant_missing'
    when p_variant_id is not null and not exists (select 1 from public.item_variants x where x.id = p_variant_id and x.item_id = v_item.id and x.active) then 'variant' end;
  if v_problem is not null then
    perform public.refuse('DKR23', jsonb_build_object('problem', v_problem), 'this cannot be chosen for the line');
  end if;
  v_line := public.interworkspace_sales_line(r.workspace_id, v_customer, public.remote_order_line_here(r.workspace_id, v_customer, v_line))
            - '{item_id,variant_id,service_id,vat_rate_id,supply}'::text[]
    || jsonb_strip_nulls(jsonb_build_object('supply', case when v_item.stockable then 'goods' else coalesce(v_item.supply_class, 'general') end,
         case when v_item.stockable then 'item_id' else 'service_id' end, v_item.id, 'variant_id', p_variant_id,
         'vat_rate_id', (select v.id from public.vat_rates v where v.id = v_item.vat_rate_id and v.active)));
  v_line := v_line || public.interworkspace_sales_price(r.workspace_id, v_customer, v_line, (select e from jsonb_array_elements(r.terms -> 'lines') e where e ->> 'id' = p_line_id));
  v_rev := public.remote_order_draft_plain(p_sales_order_id);
  if not exists (select 1 from jsonb_array_elements(v_rev.lines) e where e ->> 'line_id' = p_line_id) then
    perform public.refuse('DKR21', '{"problem": "draft"}', 'the draft has not the lines of the order any more');
  end if;
  select * into v_sale from public.customer_orders o where o.id = p_sales_order_id for update;
  perform public.save_customer_order_draft_core(r.workspace_id, v_me, v_sale.id, v_rev.draft_version, v_sale.subject_member_id, v_rev.ordered_on, v_rev.requested_on,
    v_rev.buyer_reference, v_rev.notes, (select jsonb_agg(case when e ->> 'line_id' = p_line_id then (e - '{item_id,variant_id,service_id,vat_rate_id,supply}'::text[]) || v_line else e end order by i)
                                           from jsonb_array_elements(v_rev.lines) with ordinality x(e, i)), null, null, null);
  perform public.remote_order_draft_plain(p_sales_order_id);
  update public.remote_orders o set lines = (select jsonb_agg(case when e ->> 'id' <> p_line_id then e else (e - 'item_id' - 'variant_id')
        || jsonb_strip_nulls(jsonb_build_object('item_id', v_item.id, 'variant_id', p_variant_id, 'choice', jsonb_build_object('choice', p_choice, 'name', v_item.name,
             'variant', public.stock_variant_label(p_variant_id), 'code', public.interworkspace_seller_code(r.workspace_id, v_item.id, p_variant_id), 'by', v_me, 'at', public.business_now(r.workspace_id)))) end order by i)
      from jsonb_array_elements(o.lines) with ordinality x(e, i)) where o.id = r.id returning * into r;
  return public.remote_order_json(r);
end;
$function$
