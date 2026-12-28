-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.goods_place_state(p_country text, p_postal text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select case
      when c in ('MC', 'XI', 'GP', 'MQ', 'GF', 'RE', 'YT', 'BL', 'MF', 'PM', 'WF', 'PF', 'NC', 'TF', 'AX', 'IC', 'EA') then 'open'
      -- a British code can begin like a country's sign (DE1, E1), so only its own signs are taken off
      when c in ('GB', 'UK') then case when p ~ '^(GB|UK)?BT' then 'open'
        when p ~ '^(GB|UK)?[A-Z]{1,2}[0-9][A-Z0-9]?[0-9][A-Z]{2}$' then 'settled' else 'asked' end
      when s.sign is null then 'settled'
      when p !~ ('^(' || s.sign || ')?[0-9]{5}$') then 'asked'
      when right(p, 5) ~ s.places then 'open' else 'settled' end
    from (select upper(btrim(coalesce(p_country, ''))) c, upper(regexp_replace(coalesce(p_postal, ''), '[^A-Za-z0-9]', '', 'g')) p) x
    left join (values ('FR', 'FR|F', '^9[78]'), ('ES', 'ES|E', '^(35|38|51|52)'), ('IT', 'IT|I', '^(23041|22061)$'),
                      ('DE', 'DE|D', '^(27498|78266)$'), ('FI', 'FI|AX', '^22'), ('GR', 'GR|EL', '^63086$'), ('EL', 'GR|EL', '^63086$'))
              s (country, sign, places) on s.country = x.c;
$function$
