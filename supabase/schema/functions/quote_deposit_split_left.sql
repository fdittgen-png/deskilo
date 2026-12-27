-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.quote_deposit_split_left(p_frozen_lines jsonb, p_draft_lines jsonb, p_amount bigint, p_taken jsonb)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  with line as (
    select x.o, (x.l ->> 'vat_percent')::numeric as percent, coalesce(x.l ->> 'vat_category', '') as category,
           -- the kind postings and the VAT return read a line by: goods, and everything else is a service
           case when x.l #>> '{commercial,supply}' = 'goods' or f.with_goods then 'goods' else 'service' end as kind,
           x.l #>> '{commercial,supply}' = 'property' as property,
           x.l #> '{commercial,sells}' is not null or f.with_goods as answered,
           case when f.with_goods then 'goods' else case x.l #>> '{commercial,supply}' when 'goods' then 'goods' when 'property' then 'service'
                else x.l #>> '{commercial,sells}' end end as sells,
           (x.l #>> '{commercial,amounts,gross_minor}')::numeric as gross,
           (select d ->> 'vat_rate_id' from jsonb_array_elements(p_draft_lines) d
             where d ->> 'line_id' = x.l #>> '{commercial,line_id}' limit 1) as rate_id
      from jsonb_array_elements(p_frozen_lines) with ordinality x (l, o)
     cross join lateral (
       select coalesce((select public.invoice_charge_fact(d, p_draft_lines) #>> '{charge,with}' = 'goods' from jsonb_array_elements(p_draft_lines) d
                         where d ->> 'line_id' = x.l #>> '{commercial,line_id}' limit 1), false) as with_goods) f),
  part as (
    select min(o) as first, percent, category, kind, bool_and(property) as property,
           case when bool_or(answered) and count(sells) = count(*) and min(sells) = max(sells) then min(sells) end as sells, sum(gross) as gross,
           (array_agg(rate_id order by o))[1] as rate_id, sum(sum(gross)) over () as whole
      from line group by percent, category, kind),
  -- what each rate still has: the deposits that stand took the rest
  still as (
    select p.first, p.percent, p.category, p.kind, p.property, p.sells, p.rate_id, r.gross, sum(r.gross) over () as whole
      from part p
     cross join lateral (
       select greatest(p.gross - coalesce(sum((t ->> 'gross_minor')::numeric), 0), 0) as gross
         from jsonb_array_elements(coalesce(p_taken, '[]'::jsonb)) t
        where (t ->> 'percent')::numeric = p.percent and t ->> 'category' = p.category and t ->> 'for' = p.kind) r),
  share as (
    select p.*, div(p_amount * p.gross, p.whole) as units,
           row_number() over (order by mod(p_amount * p.gross, p.whole) desc, p.first) as rank
      from still p where p.whole > 0 and p.gross > 0),
  final as (
    select s.*, s.units + case when s.rank <= p_amount - sum(s.units) over () then 1 else 0 end as cents from share s)
  select coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
           'percent', percent, 'category', category, 'for', kind, 'sells', sells,
           'supply', case when property then 'property' else 'general' end,
           'vat_rate_id', rate_id, 'gross_minor', cents::bigint)) order by first), '[]'::jsonb)
    from final where cents > 0
$function$
