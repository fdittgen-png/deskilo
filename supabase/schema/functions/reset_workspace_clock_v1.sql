-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.reset_workspace_clock_v1(p_workspace_id uuid, p_revision bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.workspace_clock_actor(p_workspace_id, p_revision);
  update public.workspace_clocks w
     set chosen_at = null, stands_at = null, moved_at = clock_timestamp(), arrived = true, runs = false, set_at = clock_timestamp(), set_by = auth.uid()
   where w.workspace_id = p_workspace_id and w.chosen_at is not null;
  perform set_config('deskilo.clock', '', true);
  perform public.workspace_days_again_from(p_workspace_id, public.workspace_today(p_workspace_id));
  return public.workspace_clock_v1(p_workspace_id);
end
$function$
