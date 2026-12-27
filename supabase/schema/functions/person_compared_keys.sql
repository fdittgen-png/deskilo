-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.person_compared_keys(p_first_name text, p_last_name text, p_company text, p_vat_id text, p_legal_id text, p_email text, p_phone text, p_postal_code text, p_country text)
 RETURNS text[]
 LANGUAGE sql
 IMMUTABLE SECURITY DEFINER COST 500
 SET search_path TO 'public'
AS $function$
  select array_remove(array[
           'v|' || case when f.vat ~ '^[A-Z]{2}' then regexp_replace(f.vat, '^GR', 'EL')
                        else regexp_replace(f.country, '^GR$', 'EL') || f.vat end,
           'r|' || f.legal, 'e|' || f.email, 'p|' || public.phone_compared(p_phone, p_country),
           'zn|' || f.person || '|' || f.postal, 'zc|' || f.company || '|' || f.postal,
           'n|' || f.person, 'c|' || f.company], null)
    from (select nullif(upper(regexp_replace(coalesce(p_vat_id, ''), '[^A-Za-z0-9]', '', 'g')), '') as vat,
                 upper(btrim(coalesce(p_country, ''))) as country,
                 nullif(upper(regexp_replace(coalesce(p_legal_id, ''), '[^A-Za-z0-9]', '', 'g')), '') as legal,
                 nullif(lower(btrim(coalesce(p_email, ''))), '') as email,
                 nullif(upper(regexp_replace(coalesce(p_postal_code, ''), '[^A-Za-z0-9]', '', 'g')), '') as postal,
                 public.name_compared(coalesce(p_first_name, '') || ' ' || coalesce(p_last_name, '')) as person,
                 public.name_compared(p_company) as company) f
$function$
