-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.client_record_held(p_workspace_id uuid, p_record_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (select 1 from public.client_record_holds h
                  where h.workspace_id = p_workspace_id and h.released_at is null
                    and (h.record_id is null or h.record_id = p_record_id))
$function$
