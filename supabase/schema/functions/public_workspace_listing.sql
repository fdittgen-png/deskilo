-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.public_workspace_listing()
 RETURNS TABLE(workspace_id uuid, name text, search_text text, document jsonb, updated_at timestamp with time zone)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select c.workspace_id, c.name, c.search_text, c.document, c.updated_at
    from public.public_workspace_cards c
    join public.workspaces w on w.id = c.workspace_id
   where not public.mcp_is_delegated()
     and not public.business_moved_away(w.id)
     and not (w.environment = 'dev' and exists (
           select 1 from public.workspaces r
             join public.public_workspace_cards rc on rc.workspace_id = r.id
            where r.pair_id = w.pair_id and r.id <> w.id and r.environment <> 'dev'))
$function$
