-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.einvoice_company_keys(p_vat_ids text[], p_legal_ids text[])
 RETURNS text[]
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
  with said as (
    select upper(regexp_replace(v, '[^A-Za-z0-9]', '', 'g')) as n, true as vat from unnest(p_vat_ids) v
    union all
    select upper(regexp_replace(l, '[^A-Za-z0-9]', '', 'g')), false from unnest(p_legal_ids) l)
  select coalesce(array_agg(distinct k.key), '{}'::text[])
    from said
   cross join lateral (
     select 'vat:' || n where n ~ '^FR[0-9A-Z]{2}[0-9]{9}$' or vat and n ~ '^[A-Z]{2}'
     union all
     select 'id:' || case when n ~ '^FR[0-9A-Z]{2}[0-9]{9}$' then right(n, 9)
                          -- the words around a register number ("RCS Paris 303 265 045") are not part of it
                          else coalesce(substring(n from '^[A-Z]*([0-9]{9})(?:[0-9]{5})?[A-Z]*$'), n) end
      where n ~ '^FR[0-9A-Z]{2}[0-9]{9}$' or not (vat and n ~ '^[A-Z]{2}')) k(key)
   where n <> '';
$function$
