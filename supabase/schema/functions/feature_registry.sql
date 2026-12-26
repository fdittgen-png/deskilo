-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.feature_registry()
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  select coalesce(jsonb_object_agg(e.feature_key,
           jsonb_build_object('parent', e.parent, 'default', e.default_on, 'core', e.core)
           || case when e.countries is null then '{}'::jsonb else jsonb_build_object('countries', to_jsonb(e.countries)) end
           || case when e.also_needs is null then '{}'::jsonb else jsonb_build_object('also_needs', to_jsonb(e.also_needs)) end),
         '{}'::jsonb)
    from public.feature_registry_entries e
$function$
