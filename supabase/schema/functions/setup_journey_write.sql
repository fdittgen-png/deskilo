-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.setup_journey_write(p_workspace_id uuid, p_answers jsonb, p_levels jsonb, p_expected_version integer, p_request_id uuid, p_answer_sources jsonb, p_level_sources jsonb, p_undecided text[], p_catalogue_version integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.mcp_require_native();
  return public.setup_journey_store(p_workspace_id, p_answers, p_levels, p_expected_version, p_request_id,
                                    p_answer_sources, p_level_sources, p_undecided, p_catalogue_version);
end $function$
