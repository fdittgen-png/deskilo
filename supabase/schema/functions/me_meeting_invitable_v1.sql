-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.me_meeting_invitable_v1(p_query text DEFAULT ''::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid := public.me_meeting_caller();
begin
  return coalesce((select jsonb_agg(jsonb_build_object('id', x.id, 'name', x.name, 'spaces', x.spaces)
                                    order by public.fold_for_search(x.name) collate "C", x.name collate "C", x.id) from (
    select b.user_id as id, public.me_meeting_name(b.user_id) as name,
           (array_agg(distinct w.name order by w.name))[1:3] as spaces
      from public.members a
      join public.members b on b.workspace_id = a.workspace_id
      join public.workspaces w on w.id = a.workspace_id
     where a.user_id = v_me and a.status in ('active', 'paused') and not a.is_kiosk
       and b.status in ('active', 'paused') and not b.is_kiosk
       and b.user_id is not null and b.user_id <> v_me
       and public.me_meeting_may_invite(v_me, b.user_id)
       and strpos(public.fold_for_search(public.me_meeting_name(b.user_id)), public.fold_for_search(coalesce(btrim(p_query), ''))) > 0
     group by b.user_id
     order by public.fold_for_search(public.me_meeting_name(b.user_id)) collate "C", public.me_meeting_name(b.user_id) collate "C", 1
     limit 50) x), '[]'::jsonb);
end;
$function$
