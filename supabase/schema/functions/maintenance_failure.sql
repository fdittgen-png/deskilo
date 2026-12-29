-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.maintenance_failure(p_kind text, p_id text, p_sqlstate text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  raise log 'a job could not do % % (%)', p_kind, p_id, p_sqlstate;
  return jsonb_build_object('item', p_kind || ':' || p_id, 'reason', public.maintenance_reason(p_sqlstate));
end;
$function$
