-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_place(p_workspace_id uuid, p_kind text)
 RETURNS uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select id from public.stock_locations
   where workspace_id = p_workspace_id
     and kind = p_kind
     and (p_kind <> 'warehouse' or code = 'MAIN')
   order by created_datetime
   limit 1;
$function$
