-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.resolved_feature_flags(p_flags jsonb)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  with registry as materialized (select public.feature_registry() as features)
  select coalesce(jsonb_object_agg(f.key,
           case when jsonb_typeof(p_flags -> f.key) = 'boolean' then (p_flags -> f.key)::boolean
                else coalesce((f.value ->> 'default')::boolean and (f.value ->> 'core')::boolean, false) end), '{}'::jsonb)
         || coalesce((select jsonb_object_agg(e.key, e.value)
                        from registry r cross join jsonb_each(coalesce(public.feature_flags_without_marks(p_flags), '{}'::jsonb)) e
                       where not r.features ? e.key
                         and jsonb_typeof(e.value) = 'boolean'), '{}'::jsonb)
    from registry r cross join lateral jsonb_each(r.features) f;
$function$
