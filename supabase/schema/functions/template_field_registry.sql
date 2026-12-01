-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.template_field_registry()
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  select coalesce(jsonb_agg(e.entry || jsonb_build_object('id', e.field_id) order by e.field_id collate "C"), '[]'::jsonb)
    from public.template_field_entries e
$function$
