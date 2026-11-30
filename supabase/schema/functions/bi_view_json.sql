-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.bi_view_json(v bi_views)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object(
    'id', v.id, 'scope', v.scope, 'name', v.name,
    'definition', public.bi_definition_for_reader(v.workspace_id, v.definition),
    'withheld', (select count(*) from public.bi_definition_metrics(v.definition) m
                  where not public.bi_metric_readable(v.workspace_id, m)),
    'is_default', v.is_default, 'revision', v.revision,
    'mine', v.user_id = auth.uid());
$function$
