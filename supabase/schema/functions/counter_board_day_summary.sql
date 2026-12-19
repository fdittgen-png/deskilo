-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_board_day_summary(p_close jsonb)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
  select jsonb_build_object(
    'day_close_id', p_close -> 'day_close_id',
    'number', p_close -> 'number',
    'business_date', coalesce(p_close -> 'business_date', p_close #> '{report,business_date}'),
    'sessions', coalesce(jsonb_array_length(p_close #> '{report,sessions}'), 0),
    'sales_total_minor', p_close #> '{report,sales_total_minor}',
    'differences_minor', p_close #> '{report,differences_minor}',
    'receipts', coalesce(p_close #> '{report,receipts,count}', '0'::jsonb),
    'replayed', coalesce(p_close -> 'replayed', 'false'::jsonb))
$function$
