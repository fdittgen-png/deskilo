-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.place_rating_summary(p_workspace uuid, p_kind text, p_resource uuid, p_member uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object(
    'average', (select round(avg(r.stars)::numeric, 2)
                  from public.resource_ratings r
                 where r.workspace_id = p_workspace and r.kind = p_kind and r.resource_id = p_resource),
    'count', (select count(*) from public.resource_ratings r
               where r.workspace_id = p_workspace and r.kind = p_kind and r.resource_id = p_resource),
    'mine', (select r.stars from public.resource_ratings r
              where r.member_id = p_member and r.kind = p_kind and r.resource_id = p_resource),
    'favorite', exists (select 1 from public.resource_favorites f
                         where f.member_id = p_member and f.kind = p_kind and f.resource_id = p_resource));
$function$
