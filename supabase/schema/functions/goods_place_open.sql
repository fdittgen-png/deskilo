-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.goods_place_open(p_country text, p_postal text)
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select c in ('MC', 'XI', 'GP', 'MQ', 'GF', 'RE', 'YT', 'BL', 'MF', 'PM', 'WF', 'PF', 'NC', 'TF', 'AX', 'IC', 'EA')
      or (c = 'FR' and p ~ '^9[78]') or (c in ('GB', 'UK') and p ~ '^BT') or (c = 'ES' and p ~ '^(35|38|51|52)')
      or (c = 'IT' and p in ('23041', '22061')) or (c = 'DE' and p in ('27498', '78266')) or (c = 'FI' and p ~ '^22')
      or (c in ('GR', 'EL') and p = '63086')
    from (select upper(btrim(coalesce(p_country, ''))) c, upper(regexp_replace(coalesce(p_postal, ''), '\s', '', 'g')) p) x;
$function$
