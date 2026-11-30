-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.set_workspace_rating(p_workspace uuid, p_stars integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.mcp_require_native();
  perform public.workspace_feedback_check(p_workspace);
  if p_stars is not null and p_stars not between 0 and 5 then
    raise exception 'a rating is from 0 to 5 stars';
  end if;
  if p_stars is null then
    delete from public.workspace_ratings where user_id = auth.uid() and workspace_id = p_workspace;
  else
    insert into public.workspace_ratings (user_id, workspace_id, stars) values (auth.uid(), p_workspace, p_stars)
    on conflict (user_id, workspace_id) do update set stars = excluded.stars;
  end if;
  return public.workspace_feedback_summary(p_workspace);
end;
$function$
