-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.absence_unask(p_absence_id uuid, p_me uuid)
 RETURNS void
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  update public.events set status = 'withdrawn', decided_at = public.business_now(workspace_id), payload = payload || jsonb_build_object('withdrawn_by', p_me)
   where type = 'member_absence' and status = 'pending' and payload ->> 'absence_id' = p_absence_id::text
$function$
