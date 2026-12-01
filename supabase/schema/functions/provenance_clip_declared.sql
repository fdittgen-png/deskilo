-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.provenance_clip_declared(p_declared jsonb)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select coalesce(jsonb_object_agg(x.k, x.v), '{}'::jsonb)
    from (select e.key as k, to_jsonb(left(e.value #>> '{}', 120)) as v
            from jsonb_each(case when jsonb_typeof(p_declared) = 'object'
                                 then p_declared else '{}'::jsonb end) e
           where e.key in ('renderer', 'renderer_version', 'app_version', 'format')
             and jsonb_typeof(e.value) = 'string') x
$function$
