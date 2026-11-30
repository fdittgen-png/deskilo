-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_google_session()
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
  select auth.uid() is not null
     and public.mcp_has_google_identity()
     and coalesce(auth.jwt()->'amr', '[]'::jsonb) @> '[{"method": "oauth"}]'::jsonb;
$function$
