-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.normalized_country_codes(p_codes text[])
 RETURNS text[]
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  select array_agg(kept.code order by kept.first_at)
    from (select c.code, min(m.ord) as first_at
            from unnest(p_codes) with ordinality as m(member, ord)
            cross join lateral (select btrim(m.member, E' \t\r\n') as v) t
            cross join lateral (
              select case
                when t.v is null or t.v = '' then null
                when lower(t.v) = '@eu' then '@eu'
                when public.country_known(upper(t.v), 'postal') then upper(t.v)
                else coalesce(
                  (select min(a.value ->> 'alias_of')
                     from public.tax_reference a
                    where a.country = upper(t.v)
                      and public.country_known(a.value ->> 'alias_of', 'postal')
                   having count(distinct a.value ->> 'alias_of') = 1),
                  (select min(n.country)
                     from public.tax_reference n
                     cross join lateral jsonb_each_text(n.value -> 'names') x
                    where n.domain = 'postal_country' and lower(x.value) = lower(t.v)
                   having count(distinct n.country) = 1))
              end as code) c
           where c.code is not null
           group by c.code) kept
$function$
