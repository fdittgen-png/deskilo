-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.goods_proof_ways(p_invoice invoices)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(jsonb_agg(jsonb_build_object('kind', w.kind, 'from', w.goes_from, 'to', w.goes_to, 'sender', w.sender, 'delivered_on', w.delivered,
           'day', case when w.kind = 'union' then (date_trunc('month', w.delivered::timestamp) + make_interval(months => 1, days => 9))::date else w.delivered end,
           'due', w.kind = 'union', 'kinds', to_jsonb(public.goods_proof_kinds(w.kind, a.alone)),
           'missing', to_jsonb(public.goods_proof_missing(w.kind, w.sender, a.alone, (
             select coalesce(jsonb_agg(jsonb_build_object('kind', r.kind, 'issuer', r.issuer)), '[]'::jsonb) from public.goods_proof_records r
              where r.invoice_id = p_invoice.id and r.country_to = w.goes_to and r.withdrawn_on is null))))
           order by w.goes_to collate "C"), '[]'::jsonb)
    from (select distinct on (f ->> 'to') f ->> 'kind' kind, f ->> 'from' goes_from, f ->> 'to' goes_to, f ->> 'sender' sender, (f ->> 'delivered_on')::date delivered
            from jsonb_array_elements(p_invoice.lines) l cross join lateral (select l #> '{commercial,tax_facts,free_of_vat}' f) x
           where f is not null order by f ->> 'to', f ->> 'delivered_on') w
    cross join lateral (select public.goods_arrival_enough(w.goes_from, w.delivered) alone) a;
$function$
