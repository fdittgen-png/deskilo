-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.workspace_owners(p_workspace_id uuid)
 RETURNS TABLE(member_id uuid, name text, email text)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not public.is_platform_owner() then raise exception 'platform owners only' using errcode = 'DKN01'; end if;
  insert into public.platform_access_log (user_id, workspace_id, category)
  values (auth.uid(), p_workspace_id, 'owners');
  return query
    select m.id,
           coalesce(nullif(public.profile_full_name(p), ''), p.display_name, ''),
           coalesce(nullif(p.email, ''), u.email, '')
      from public.members m
      left join public.profiles p on p.id = m.user_id
      left join auth.users u on u.id = m.user_id
     where m.workspace_id = p_workspace_id and m.is_owner
     order by 2;
end;
$function$
