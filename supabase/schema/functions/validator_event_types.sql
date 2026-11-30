-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.validator_event_types()
 RETURNS TABLE(ws_id uuid, event_type text)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select m.workspace_id, t.t
    from public.members m
    cross join lateral public.member_validator_types(m.id) as t(t)
   where m.user_id = auth.uid() and m.status = 'active';
$function$
