-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.bank_original_access(p_workspace_id uuid, p_write boolean)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select p_workspace_id is not null
     and auth.uid() is not null
     and not public.mcp_is_delegated()
     and exists (select 1 from public.members m
                  where m.workspace_id = p_workspace_id and m.user_id = auth.uid()
                    and m.status = 'active')
     and public.feature_effective(p_workspace_id, 'bankImport')
     and case when p_write then public.has_permission(p_workspace_id, 'issueInvoices')
              else public.bank_statement_reader(p_workspace_id) end;
$function$
