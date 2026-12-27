-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.my_joined_records_v1(p_workspace uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(jsonb_agg(jsonb_build_object('record_id', j.id, 'joined_into', j.joined_into) order by j.id), '[]'::jsonb)
    from public.members me
    cross join lateral unnest(public.member_records(me.id)) r(id)
    join public.members j on j.id = r.id and j.joined_into is not null
   where me.workspace_id = p_workspace and me.user_id = auth.uid() and j.id <> me.id;
$function$
