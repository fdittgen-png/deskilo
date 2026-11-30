-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.workspace_feedback_summary(p_workspace uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object(
    'average', (select round(avg(r.stars)::numeric, 2) from public.workspace_ratings r where r.workspace_id = p_workspace),
    'count', (select count(*) from public.workspace_ratings r where r.workspace_id = p_workspace),
    'mine', (select r.stars from public.workspace_ratings r where r.workspace_id = p_workspace and r.user_id = auth.uid()),
    'favorite', exists (select 1 from public.workspace_favorites f
                         where f.workspace_id = p_workspace and f.user_id = auth.uid()));
$function$
