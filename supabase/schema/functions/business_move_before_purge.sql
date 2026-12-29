-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_move_before_purge()
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_gone integer;
begin
  delete from public.business_move_before where came_at <= now() - make_interval(days => 30) and not public.business_at_rest(workspace_id);
  get diagnostics v_gone = row_count;
  return v_gone;
end
$function$
