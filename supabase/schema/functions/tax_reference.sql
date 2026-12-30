-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.tax_reference(p_domain text, p_country text, p_on date)
 RETURNS TABLE(id uuid, domain text, country text, key text, valid_from date, valid_to date, value jsonb, source text, confirmed boolean)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if auth.uid() is null then raise exception 'not authenticated'; end if;
  return query
    select t.id, t.domain, t.country, t.key, t.valid_from, t.valid_to, t.value, t.source, t.confirmed
      from public.tax_reference t
     where (p_domain is null or t.domain = p_domain)
       and (p_country is null or t.country = upper(btrim(p_country)) or t.country = '*')
       and t.valid_from <= coalesce(p_on, current_date) -- real time: nobody handed in a day
       and (t.valid_to is null or t.valid_to > coalesce(p_on, current_date)) -- real time: nobody handed in a day
     order by t.domain, t.country, t.key;
end;
$function$
