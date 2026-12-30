-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.overview_count_figure(p_kpi text, p_from text, p_to text, p_scope jsonb, p_count bigint)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object(
    'kpi', p_kpi, 'version', 1, 'from', p_from, 'to', p_to, 'value', p_count, 'count', p_count, 'currency', '',
    'quality', case when (p_scope ->> 'current')::boolean then '[]'::jsonb else '["not_recorded"]'::jsonb end,
    'reasons', case when (p_scope ->> 'current')::boolean then '[]'::jsonb else '["current_state"]'::jsonb end,
    'computed_at', coalesce((p_scope ->> 'at')::timestamptz, now())) -- real time: a count for no business
$function$
