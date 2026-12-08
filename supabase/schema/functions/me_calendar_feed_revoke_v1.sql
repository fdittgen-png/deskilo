-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.me_calendar_feed_revoke_v1()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid := public.me_calendar_feed_caller();
begin
  delete from public.me_calendar_feeds f where f.user_id = v_me;
  return jsonb_build_object('active', false);
end;
$function$
