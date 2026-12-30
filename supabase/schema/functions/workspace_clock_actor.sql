-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.workspace_clock_actor(p_workspace_id uuid, p_revision bigint)
 RETURNS workspace_clocks
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare c public.workspace_clocks;
begin
  if not public.workspace_clock_may(p_workspace_id) then
    perform public.refuse('DKN01', null, 'only the owner of this business and the platform owner choose its date');
  end if;
  perform public.workspace_clock_hold(p_workspace_id);
  select * into c from public.workspace_clocks w where w.workspace_id = p_workspace_id;
  if p_revision is distinct from coalesce(c.revision, 0) then
    perform public.refuse('DKT03', jsonb_build_object('revision', coalesce(c.revision, 0)), 'the date was changed meanwhile: look at it again');
  end if;
  return c;
end
$function$
