-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.role_holds(ws uuid, p_role text, perm text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select case p_role
    when 'owner' then true
    when 'co_owner' then (case when w.role_permissions ? 'co_owner' then w.role_permissions->'co_owner' ? perm else true end)
    when 'admin' then (case when w.role_permissions ? 'admin' then w.role_permissions->'admin' ? perm
                            else perm in ('manageMembers','manageDocuments','manageServices','approveExpenses','viewFinances',
                                          'viewNegotiations','manageNegotiations','paymentTermsEdit','manageSites','manageReservations',
                                          'operateKiosk','exportData','viewPersonalData','deployToDev','accessProd') end)
    else (w.role_permissions ? 'member' and w.role_permissions->'member' ? perm) end
  from public.workspaces w where w.id = ws;
$function$
