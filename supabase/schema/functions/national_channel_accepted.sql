-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.national_channel_accepted(p_workspace_id uuid, p_country text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce((select public.national_channel_issuing_open(w.id, p_country, w.vat_id, w.legal_id)
                     from public.workspaces w where w.id = p_workspace_id), false)
$function$
