-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.interworkspace_variant_text(p_line jsonb)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
  select case when coalesce(p_line ->> 'variant', '') = '' or position(p_line ->> 'variant' in coalesce(p_line ->> 'description', '')) > 0 then p_line
    else p_line || jsonb_build_object('description', concat_ws(' · ', nullif(btrim(p_line ->> 'description'), ''), p_line ->> 'variant')) end;
$function$
