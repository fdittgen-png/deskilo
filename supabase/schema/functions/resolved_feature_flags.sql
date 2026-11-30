-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.resolved_feature_flags(p_flags jsonb)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  select coalesce(jsonb_object_agg(k, public.feature_raw(p_flags, k)), '{}'::jsonb)
         || coalesce((select jsonb_object_agg(e.key, e.value)
                        from jsonb_each(coalesce(p_flags, '{}'::jsonb)) e
                       where not public.feature_registry() ? e.key
                         and jsonb_typeof(e.value) = 'boolean'), '{}'::jsonb)
    from jsonb_object_keys(public.feature_registry()) k;
$function$
