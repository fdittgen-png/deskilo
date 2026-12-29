-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_rest_lock(p_businesses uuid[])
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform set_config('lock_timeout', '2s', true);
  lock table public.businesses_at_rest in access exclusive mode;
  perform 1 from public.workspaces w where w.id = any (p_businesses) order by w.id for no key update;
exception when lock_not_available or deadlock_detected then
  perform public.refuse('DKR25', jsonb_build_object('reason', 'busy'), 'the server is busy just now: nothing was changed, try again in a moment');
end
$function$
