-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.my_reachable_people()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.mcp_require_native();
  if auth.uid() is null then raise exception 'not authenticated'; end if;
  return coalesce((select jsonb_agg(to_jsonb(x) order by x.workspace_name, x.name, x.id) from (
    select w.id as workspace_id, w.name as workspace_name,
           p.id, p.display_name as name
      from public.members me
      join public.workspaces w on w.id = me.workspace_id
      join public.members other
        on other.workspace_id = me.workspace_id
       and other.status = 'active'
       and other.user_id is not null
       and other.user_id <> auth.uid()
      join public.profiles p on p.id = other.user_id
     where me.user_id = auth.uid()
       and me.status = 'active'
       and public.feature_effective(w.id, 'membersDirectory')
       and public.account_field_visible_to(p.id, 'reachability', auth.uid())
     order by w.name, p.display_name, p.id
     limit 1000) x), '[]'::jsonb);
end;
$function$
