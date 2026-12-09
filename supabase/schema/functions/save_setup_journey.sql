-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.save_setup_journey(p_workspace_id uuid, p_answers jsonb, p_levels jsonb, p_expected_version integer, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select public.setup_journey_write(p_workspace_id, p_answers, p_levels, p_expected_version, p_request_id,
                                    null, null, null, null);
$function$

CREATE OR REPLACE FUNCTION public.save_setup_journey(p_workspace_id uuid, p_answers jsonb, p_levels jsonb, p_expected_version integer, p_request_id uuid, p_answer_sources jsonb, p_level_sources jsonb, p_undecided text[], p_catalogue_version integer)
 RETURNS jsonb
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select public.setup_journey_write(p_workspace_id, p_answers, p_levels, p_expected_version, p_request_id,
                                    coalesce(p_answer_sources, '{}'::jsonb), coalesce(p_level_sources, '{}'::jsonb),
                                    coalesce(p_undecided, '{}'), p_catalogue_version);
$function$
