-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.interworkspace_auto_said(p_on boolean, p_since timestamp with time zone, p_by uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select jsonb_build_object('auto_accept', p_on) || jsonb_strip_nulls(jsonb_build_object('auto_accept_since', p_since,
    'auto_accept_by', (select nullif(public.profile_full_name(p), '') from public.members m join public.profiles p on p.id = m.user_id where m.id = p_by)));
$function$
