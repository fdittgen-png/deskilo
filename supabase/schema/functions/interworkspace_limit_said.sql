-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.interworkspace_limit_said(p_percent numeric, p_cents bigint, p_notice boolean)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
  select jsonb_strip_nulls(jsonb_build_object('auto_limit_percent', trim_scale(p_percent), 'auto_limit_cents', p_cents,
    'auto_limit_notice', case when p_notice then true end));
$function$
