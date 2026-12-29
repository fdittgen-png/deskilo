-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.purchase_lines_keep_variants(p_was jsonb, p_lines jsonb)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
  with was as (
    select e ->> 'service_id' as item, e ->> 'variant_id' as variant, row_number() over (partition by e ->> 'service_id' order by i) as place,
           jsonb_build_array(btrim(e ->> 'description'), trim_scale((e ->> 'quantity')::numeric), coalesce(e ->> 'unit', ''), (e ->> 'unit_price_cents')::numeric) as said
      from jsonb_array_elements(p_was) with ordinality x(e, i) where e ->> 'service_id' is not null
  ), item as (
    select w.item, count(*) as many, count(distinct coalesce(w.variant, '')) as kinds, min(w.variant) as variant from was w group by w.item
  ), line as (
    select e, i, lower(e ->> 'service_id') as item, not e ? 'variant_id' as asks,
           row_number() over (partition by lower(e ->> 'service_id') order by i) as place, count(*) over (partition by lower(e ->> 'service_id')) as many,
           case when p_was <> '[]' then jsonb_build_array(btrim(e ->> 'description'), trim_scale(nullif(e ->> 'quantity', '')::numeric), btrim(coalesce(e ->> 'unit', '')),
             nullif(e ->> 'unit_price_cents', '')::numeric) end as said
      from jsonb_array_elements(p_lines) with ordinality x(e, i)
  ), seen as (
    select l.*, exists (select 1 from was w where w.item = l.item and w.said = l.said)
            and not exists (select 1 from was w where w.item = l.item and w.place = l.place and w.said = l.said) as moved from line l
  )
  select jsonb_agg(case when not s.asks or k.item is null then s.e else s.e || jsonb_build_object('variant_id', case
      when k.kinds = 1 then case when s.place <= k.many then k.variant end
      when (select count(distinct coalesce(w.variant, '')) from was w where w.item = s.item and w.said = s.said) = 1
        then (select min(w.variant) from was w where w.item = s.item and w.said = s.said)
      when s.many = k.many and not exists (select 1 from seen o where o.item = s.item and o.moved)
        then (select w.variant from was w where w.item = s.item and w.place = s.place) end) end order by s.i)
    from seen s left join item k on k.item = s.item;
$function$
