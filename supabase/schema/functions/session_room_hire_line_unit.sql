-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_room_hire_line_unit(p_unit text)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select case p_unit
    when 'hour' then '{"code": "hour", "label": "h", "un_ece_code": "HUR"}'
    when 'day' then '{"code": "day", "label": "d", "un_ece_code": "DAY"}'
    when 'week' then '{"code": "week", "label": "wk", "un_ece_code": "WEE"}'
    when 'month' then '{"code": "month", "label": "mo", "un_ece_code": "MON"}'
    when 'year' then '{"code": "year", "label": "yr", "un_ece_code": "ANN"}'
    else '{"code": "piece", "label": "pc", "un_ece_code": "C62"}'
  end::jsonb
$function$
