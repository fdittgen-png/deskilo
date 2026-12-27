-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.configuration_setup_export(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object('answers', x.answers, 'levels', x.levels, 'catalogue_version', x.catalogue_version))), '[]'::jsonb)
    from (select j.catalogue_version,
                 (select coalesce(jsonb_object_agg(k, v), '{}'::jsonb) from jsonb_each(j.answers) a(k, v)
                   where k <> all (coalesce(j.undecided_answers, '{}')) and coalesce(j.answer_sources->>k, '') <> 'inferred') as answers,
                 (select coalesce(jsonb_object_agg(k, v), '{}'::jsonb) from jsonb_each(j.levels) l(k, v)
                   where coalesce(j.level_sources->>k, '') <> 'inferred') as levels
            from public.workspace_setup_journeys j where j.workspace_id = p_workspace_id) x
   where x.answers <> '{}'::jsonb or x.levels <> '{}'::jsonb;
$function$
