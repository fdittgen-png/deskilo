-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_member_outcome(p_status text, p_data jsonb, p_member_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select public.mcp_outcome(p_status, coalesce(p_data, '{}'::jsonb)
    || coalesce(public.mcp_member_view(p_member_id), '{}'::jsonb));
$function$
