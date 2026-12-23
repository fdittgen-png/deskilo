-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.unchosen_plans_json(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object(
    'people', coalesce(jsonb_agg(jsonb_build_object('member_id', p.member_id, 'share', p.share,
                                                    'monthly_minor', p.monthly_minor) order by p.member_id), '[]'::jsonb),
    'monthly_minor', coalesce(sum(p.monthly_minor), 0),
    'revision', md5(coalesce(string_agg(concat_ws(':', p.member_id, p.share, p.monthly_minor), ',' order by p.member_id), '')))
    from public.unchosen_plan_people(p_workspace_id) p;
$function$
