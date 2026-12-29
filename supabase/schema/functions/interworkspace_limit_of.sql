-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.interworkspace_limit_of(p_link_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select jsonb_strip_nulls(jsonb_build_object('percent', s.said -> 'auto_limit_percent', 'cents', s.said -> 'auto_limit_cents'))
    from (select public.interworkspace_limit_at(p_link_id) as said) s;
$function$
