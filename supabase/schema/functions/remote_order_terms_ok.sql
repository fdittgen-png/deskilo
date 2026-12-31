-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.remote_order_terms_ok(p_terms jsonb)
 RETURNS boolean
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
  select case when jsonb_typeof(p_terms) is distinct from 'object' or jsonb_typeof(p_terms -> 'lines') is distinct from 'array' then false
    else coalesce(p_terms ->> 'currency', '') ~ '^[A-Z]{3}$' and coalesce(length(p_terms ->> 'reference'), 0) <= 200
     and pg_input_is_valid(coalesce(p_terms ->> 'wanted_on', '2000-01-01'), 'date')
     and jsonb_array_length(p_terms -> 'lines') > 0
     and case coalesce(jsonb_typeof(p_terms -> 'delivery'), 'none') when 'none' then true
           when 'object' then not exists (select 1 from jsonb_each(p_terms -> 'delivery') d where jsonb_typeof(d.value) <> 'string' or length(d.value #>> '{}') > 500)
           else false end
     and (select count(distinct e ->> 'id') = count(*) and bool_and(coalesce(jsonb_typeof(e) = 'object'
             and pg_input_is_valid(coalesce(e ->> 'id', ''), 'uuid') and length(coalesce(e ->> 'description', '')) <= 500
             and coalesce(jsonb_typeof(e -> 'description'), 'string') = 'string' and coalesce(jsonb_typeof(e -> 'article_code'), 'string') = 'string'
             and coalesce(e ->> 'quantity', '') ~ '^[0-9]{1,9}([.][0-9]{1,9})?$' and (e ->> 'quantity') ~ '[1-9]'
             and coalesce(e ->> 'unit_price_cents', '') ~ '^[0-9]{1,12}$'
             and (e -> 'price_with_vat' is null or coalesce(e #>> '{price_with_vat,cents}', '') ~ '^[0-9]{1,12}$' and coalesce(e #>> '{price_with_vat,percent}', '') ~ '^[0-9]{1,3}([.][0-9]{1,4})?$')
             and length(coalesce(e ->> 'article_code', '')) <= 200 and length(coalesce(e ->> 'buyer_code', '')) <= 200
             and (e -> 'unit' is null or length(coalesce(e #>> '{unit,code}', '')) between 1 and 20 and length(coalesce(e #>> '{unit,label}', '')) <= 100), false))
            from jsonb_array_elements(p_terms -> 'lines') e) end
$function$
