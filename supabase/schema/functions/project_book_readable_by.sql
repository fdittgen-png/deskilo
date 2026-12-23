-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.project_book_readable_by(p_member_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (select 1 from public.members m
                  where m.id = p_member_id and m.status = 'active'
                    and public.feature_effective(m.workspace_id, 'standaloneInvoicing')
                    and public.member_has_permission(m.id, 'issueInvoices'))
$function$
