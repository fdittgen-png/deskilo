-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.document_goods_abroad(p_workspace_id uuid, p_subject uuid, p_header jsonb, p_lines jsonb, p_quote_id uuid, p_order_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_facts jsonb;
  v_said jsonb;
  v_lines jsonb;
begin
  if not exists (select 1 from jsonb_array_elements(case when jsonb_typeof(p_lines) = 'array' then p_lines else '[]'::jsonb end) e
                  where e ->> 'supply' = 'goods') then return null; end if;
  v_facts := public.goods_abroad_facts(p_workspace_id, p_subject);
  if p_header is null then v_facts := v_facts || jsonb_build_object('from_country', v_facts -> 'seller_country'); end if;
  v_said := public.goods_home_vat_said(p_quote_id, p_order_id);
  select jsonb_agg(jsonb_build_object('line_id', w.e -> 'line_id', 'no', w.i, 'from', v_facts ->> 'from_country', 'to', w.goes,
           'address_id', w.d -> 'address_id',
           'answer', public.goods_abroad_answer(v_facts ->> 'customer_country', v_facts ->> 'treatment', v_facts ->> 'seller_country',
                       v_facts ->> 'from_country', w.goes,
                       v_said @> jsonb_build_array(jsonb_build_object('from', v_facts ->> 'from_country', 'to', w.goes)))) order by w.i)
    into v_lines
    from (select t.e, t.i, x.d, public.eu_country_code(case
                   when x.d is null then v_facts ->> 'from_country'
                   -- a country that was filled in is read again where it was missing
                   when x.d ? 'country_assumed' and x.d ->> 'source' = 'saved' then
                     (select a.country_code from public.customer_addresses a
                       where a.workspace_id = p_workspace_id and a.id::text = x.d ->> 'address_id')
                   when x.d ? 'country_assumed' then v_facts ->> 'customer_country'
                   else x.d ->> 'country_code' end) goes
            from jsonb_array_elements(p_lines) with ordinality t (e, i)
            cross join lateral (select public.document_line_destination(p_header, t.e) d) x
           where t.e ->> 'supply' = 'goods') w;
  return v_facts || jsonb_build_object('lines', v_lines, 'said', v_said,
    'needs', (select coalesce(jsonb_agg(distinct (l ->> 'answer') collate "C" order by (l ->> 'answer') collate "C"), '[]'::jsonb) from jsonb_array_elements(v_lines) l
               where l ->> 'answer' not in ('ok', 'customer_abroad')),
    'state', case when v_lines @> '[{"answer": "customer_abroad"}]' then 'refused'
                  when exists (select 1 from jsonb_array_elements(v_lines) l where l ->> 'answer' <> 'ok') then 'open' else 'ok' end)
    || case when p_header #>> '{delivery_term,code}' is not null and public.feature_effective(p_workspace_id, 'goodsDelivery') is true
            then jsonb_build_object('term', p_header -> 'delivery_term'
                   || jsonb_build_object('senders', public.delivery_terms() -> (p_header #>> '{delivery_term,code}'))) else '{}'::jsonb end;
end
$function$
