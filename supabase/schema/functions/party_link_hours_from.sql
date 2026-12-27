-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.party_link_hours_from(l party_links)
 RETURNS date
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select case when l.hours_shared_at is not null then coalesce(l.hours_shared_from, (
           select (coalesce(l.decided_at, l.hours_shared_at) at time zone w.timezone)::date from public.workspaces w where w.id = l.workspace_id)) end
$function$
