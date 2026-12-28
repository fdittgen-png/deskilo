-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.goods_place_state(p_country text, p_postal text, p_on date)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select case
      when r.value is null then 'settled'
      when r.codes is null then 'open'
      -- where the places have codes of digits the country has codes of five digits; the others are British ones, and those can
      -- begin like a sign of one letter (E1, G1), so only the whole sign is taken off them
      when r.digits and n.code !~ ('^(' || c.country || '|' || left(c.country, 1) || ')?[0-9]{5}$') then 'asked'
      when exists (select 1 from unnest(r.codes) o where starts_with(case when r.digits then right(n.code, 5) else regexp_replace(n.code, '^' || c.country, '') end, o))
        then 'open'
      when not r.digits and n.code !~ ('^(' || c.country || ')?[A-Z]{1,2}[0-9][A-Z0-9]?[0-9][A-Z]{2}$') then 'asked'
      else 'settled' end
    from (select public.eu_country_code(p_country) country, upper(regexp_replace(coalesce(p_postal, ''), '[^A-Za-z0-9]', '', 'g')) code) c
    -- the second sign some countries have is read as the first
    cross join lateral (select case when c.country = 'FI' then regexp_replace(c.code, '^AX', 'FI') when c.country = 'GR' then regexp_replace(c.code, '^EL', 'GR')
                                    when c.country = 'GB' then regexp_replace(c.code, '^UK', 'GB') else c.code end code) n
    left join lateral (select x.value, x.codes, not exists (select 1 from unnest(x.codes) o where o !~ '^[0-9]+$') digits
                         from (select t.value, case when t.value ? 'outside_vat_postal_codes'
                                                    then array(select jsonb_array_elements_text(t.value -> 'outside_vat_postal_codes')) end codes
                                 from public.tax_reference t
                                where t.domain = 'issuing_gate' and t.key = 'goods_territory' and t.country = c.country
                                  -- without a day the row that stays in force counts, never no row
                                  and t.valid_from <= coalesce(p_on, 'infinity') and (t.valid_to is null or t.valid_to > coalesce(p_on, 'infinity'))
                                order by t.valid_from desc limit 1) x) r on true;
$function$
