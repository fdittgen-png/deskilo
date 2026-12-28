-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.goods_union_last_day(p_country text, p_delivered date)
 RETURNS date
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select case upper(btrim(p_country))
    when 'FR' then (date_trunc('month', p_delivered::timestamp) + interval '1 month 14 days')::date
    when 'DE' then (date_trunc('month', p_delivered::timestamp) + interval '2 months' - interval '1 day')::date end;
$function$
