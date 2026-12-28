-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.customer_vat_may(p_workspace_id uuid, p_subject uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select not public.mcp_is_delegated() and case o when 'person' then exists (select 1 from public.members m
                       where m.id = p_subject and m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active')
                     else public.customer_record_may(p_workspace_id, p_subject, o) end
    from public.customer_record_owner(p_workspace_id, p_subject) o;
$function$
