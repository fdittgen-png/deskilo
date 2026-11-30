-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.member_profiles(p_workspace_id uuid, p_user_ids uuid[])
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.mcp_require_native();
  if auth.uid() is null then raise exception 'not authenticated'; end if;
  if coalesce(cardinality(p_user_ids), 0) > 5000 then raise exception 'too many profiles'; end if;
  return coalesce((
    select jsonb_agg(public.member_profile_projection(s.id, s.purposes, auth.uid()) order by s.id)
      from (select u.id, public.member_profile_purposes(p_workspace_id, u.id) as purposes
              from (select distinct x as id from unnest(p_user_ids) x where x is not null) u) s
      join public.profiles p on p.id = s.id
     where cardinality(s.purposes) > 0), '[]'::jsonb);
end;
$function$
