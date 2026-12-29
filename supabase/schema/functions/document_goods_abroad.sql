-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.document_goods_abroad(p_workspace_id uuid, p_subject uuid, p_header jsonb, p_lines jsonb, p_quote_id uuid, p_order_id uuid, p_sale jsonb DEFAULT '{}'::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_facts jsonb;
  v_sale jsonb;
  v_said jsonb;
  v_ways jsonb; -- the goods lines with the copy of their address and the country they go to
  v_lines jsonb;
  v_customer jsonb;
begin
  if not exists (select 1 from jsonb_array_elements(case when jsonb_typeof(p_lines) = 'array' then p_lines else '[]'::jsonb end) e
                  where e ->> 'supply' = 'goods') then return null; end if;
  v_facts := public.goods_abroad_facts(p_workspace_id, p_subject);
  if p_header is null then v_facts := v_facts || jsonb_build_object('from_country', v_facts -> 'seller_country'); end if;
  select jsonb_agg(jsonb_build_object('line_id', t.e -> 'line_id', 'no', t.i, 'd', x.d, 'goes', public.eu_country_code(case
                   when x.d is null then coalesce(nullif(p_header #>> '{goods_way,to}', ''), v_facts ->> 'from_country')
                   -- a country that was filled in is read again where it was missing
                   when x.d ? 'country_assumed' and x.d ->> 'source' = 'saved' then
                     (select a.country_code from public.customer_addresses a
                       where a.workspace_id = p_workspace_id and a.id::text = x.d ->> 'address_id')
                   when x.d ? 'country_assumed' then v_facts ->> 'customer_country'
                   else x.d ->> 'country_code' end)) order by t.i)
    into v_ways
    from jsonb_array_elements(p_lines) with ordinality t (e, i)
    cross join lateral (select public.document_line_destination(p_header, t.e) d) x
   where t.e ->> 'supply' = 'goods';
  if p_header is not null and v_facts ->> 'customer_country' <> v_facts ->> 'seller_country' then
    v_sale := public.goods_sale_facts(p_workspace_id, p_subject, p_header, v_facts ->> 'seller_country',
                jsonb_build_object('vat_id', public.document_vat_id(p_workspace_id, p_subject, p_header, v_facts ->> 'seller_country',
                  array(select e ->> 'goes' from jsonb_array_elements(v_ways) e))) || coalesce(p_sale, '{}'::jsonb))
              || jsonb_build_object('from_postal', public.goods_sale_postal(p_workspace_id));
    v_customer := public.standalone_invoice_buyer(p_workspace_id, p_subject);
  end if;
  v_said := public.goods_home_vat_said(p_quote_id, p_order_id);
  select jsonb_agg(jsonb_build_object('line_id', w.line_id, 'no', w.no, 'from', v_facts ->> 'from_country', 'to', w.goes,
           'address_id', w.d -> 'address_id', 'answer', a.answer)
           || case when v_sale is not null and a.answer not in ('ok', 'home_vat', 'customer_abroad', 'customer_country', 'free_union', 'free_export')
                   then jsonb_build_object('missing', to_jsonb(public.goods_free_missing(v_facts ->> 'customer_country', v_facts ->> 'seller_country',
                                                                v_facts ->> 'from_country', w.goes, a.sale))) else '{}'::jsonb end order by w.no)
    into v_lines
    from (select e -> 'line_id' line_id, (e ->> 'no')::integer "no", nullif(e -> 'd', 'null'::jsonb) d, e ->> 'goes' goes
            from jsonb_array_elements(v_ways) e) w
   -- a postal code that was filled in is read again where the copy in the document says none that can be used, in the same town
   cross join lateral (select v_sale || jsonb_build_object('to_postal', case
                                when w.d is not null and public.goods_place_state(w.goes, w.d ->> 'postal_code', null) <> 'asked' then w.d ->> 'postal_code'
                                when w.d ->> 'source' = 'saved' then
                                  (select public.goods_copy_postal(w.d, a.city, a.postal_code) from public.customer_addresses a
                                    where a.workspace_id = p_workspace_id and a.id::text = w.d ->> 'address_id' and public.eu_country_code(a.country_code) = w.goes)
                                when w.goes = v_facts ->> 'customer_country' then public.goods_copy_postal(w.d, v_customer ->> 'city', v_customer ->> 'postal_code')
                                else w.d ->> 'postal_code' end) sale) s
   cross join lateral (select s.sale, public.goods_abroad_answer(v_facts ->> 'customer_country', v_facts ->> 'treatment', v_facts ->> 'seller_country',
                         v_facts ->> 'from_country', w.goes,
                         v_said @> jsonb_build_array(jsonb_build_object('from', v_facts ->> 'from_country', 'to', w.goes)), s.sale) answer) a;
  return v_facts || jsonb_build_object('lines', v_lines, 'said', v_said,
    'needs', (select coalesce(jsonb_agg(distinct m collate "C" order by m collate "C"), '[]'::jsonb) from jsonb_array_elements(v_lines) l
               cross join lateral jsonb_array_elements_text(coalesce(l -> 'missing', jsonb_build_array(l -> 'answer'))) m
               where m not in ('ok', 'free_union', 'free_export', 'customer_abroad')),
    'state', case when exists (select 1 from jsonb_array_elements(v_lines) l
                                where l ->> 'answer' in ('customer_abroad', 'deposit', 'territory', 'sender_customer', 'private', 'third_country')) then 'refused'
                  when exists (select 1 from jsonb_array_elements(v_lines) l where l ->> 'answer' not in ('ok', 'free_union', 'free_export')) then 'open'
                  else 'ok' end)
    || case when p_header #>> '{delivery_term,code}' is not null and public.feature_effective(p_workspace_id, 'goodsDelivery') is true
            then jsonb_build_object('term', p_header -> 'delivery_term'
                   || jsonb_build_object('senders', public.delivery_terms() -> (p_header #>> '{delivery_term,code}'))) else '{}'::jsonb end
    -- what an invoice freezes of it; a page of a customer at home has none
    || case when v_sale is not null then jsonb_build_object('sale', v_sale - 'from_postal' - 'on' - 'regime' - 'union' - 'export') else '{}'::jsonb end;
end
$function$
