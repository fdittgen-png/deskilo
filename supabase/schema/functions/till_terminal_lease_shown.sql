-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.till_terminal_lease_shown(p_lease till_terminal_leases)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select case when p_lease.id is null then null else jsonb_build_object(
    'id', p_lease.id, 'expires_at', p_lease.expires_at, 'member_id', p_lease.member_id,
    'member_name', coalesce((select nullif(btrim(p.display_name), '') from public.profiles p where p.id = p_lease.user_id), '')) end
$function$
