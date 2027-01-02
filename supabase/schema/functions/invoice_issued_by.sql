-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_issued_by(p_workspace_id uuid, p_actor members, p_customer uuid, p_business text)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(
    (select nullif(pr.display_name, '')
       from public.profiles pr
      where pr.id = p_actor.user_id
        and p_actor.workspace_id = p_workspace_id
        and p_actor.id is distinct from p_customer
        and not exists (select 1 from public.members c where c.id = p_customer and c.user_id = p_actor.user_id)
        and (p_actor.is_owner or public.member_has_permission(p_actor.id, 'issueInvoices'))),
    p_business, '');
$function$
