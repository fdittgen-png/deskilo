-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.whatsapp_group_marks_purge()
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_gone int;
begin
  delete from public.workspace_whatsapp_group_marks k where not public.business_at_rest(k.workspace_id) and k.left_at <= now() - make_interval(days => 90);
  get diagnostics v_gone = row_count;
  return v_gone;
end;
$function$
