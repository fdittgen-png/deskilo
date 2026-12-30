-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.number_sequence_period_key(p_workspace_id uuid, p_reset text, p_at timestamp with time zone DEFAULT NULL::timestamp with time zone)
 RETURNS text
 LANGUAGE sql
 STABLE
AS $function$
  select case p_reset
    when 'yearly'  then to_char(coalesce(p_at, public.business_now(p_workspace_id)) at time zone coalesce(w.timezone, 'UTC'), 'YYYY')
    when 'monthly' then to_char(coalesce(p_at, public.business_now(p_workspace_id)) at time zone coalesce(w.timezone, 'UTC'), 'YYYY-MM')
    else '' end
  from public.workspaces w where w.id = p_workspace_id;
$function$
