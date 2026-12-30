-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.maintenance_failure(p_kind text, p_id text, p_sqlstate text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  -- the business is at rest: the record waits, and that is no failure
  if p_sqlstate = 'DKR24' then return '[]'::jsonb; end if;
  raise log 'a job could not do % % (%)', p_kind, p_id, p_sqlstate;
  return jsonb_build_object('item', p_kind || ':' || p_id, 'reason', public.maintenance_reason(p_sqlstate)) || case when public.business_job_for() is null then '{}'::jsonb else jsonb_build_object('code', p_sqlstate) end;
end;
$function$
