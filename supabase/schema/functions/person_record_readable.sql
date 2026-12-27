-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.person_record_readable(p_workspace uuid, p_kind text, p_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select case p_kind
    when 'member' then exists (
      select 1 from public.members m
       where m.id = p_id and m.workspace_id = p_workspace and public.member_is_somebody(m)
         and (public.member_name_readable(m)
              or (public.billing_customers_readable(p_workspace)
                  and exists (select 1 from public.billing_parties b where b.member_id = m.id))
              or (m.status <> 'customer' and public.can_manage_managed_profile(m.id))
              or 'operational' = any (public.member_profile_purposes(p_workspace, m.user_id))
              or (m.status not in ('customer', 'pending') and public.has_permission(p_workspace, 'viewPersonalData'))))
    when 'teacher' then exists (
      select 1 from public.session_practitioners t where t.id = p_id and t.workspace_id = p_workspace
         and (public.has_permission(p_workspace, 'manageServices')
              or t.id in (select x.practitioner_id from public.session_teachers_v1(p_workspace) x)))
    when 'supplier' then exists (
      select 1 from public.suppliers s where s.id = p_id and s.workspace_id = p_workspace
         and s.workspace_id in (select public.workspaces_permitting(array['viewFinances', 'manageBilling', 'managePurchases'])))
    when 'supplier_contact' then exists (
      select 1 from public.supplier_contacts c where c.id = p_id and c.workspace_id = p_workspace
         and c.workspace_id in (select public.workspaces_permitting(array['viewFinances', 'manageBilling'])))
    when 'customer_contact' then public.billing_customers_readable(p_workspace)
      and public.feature_effective(p_workspace, 'salesOrders')
      and exists (select 1 from public.customer_contacts c join public.members m on m.id = c.member_id
                   where c.id = p_id and c.workspace_id = p_workspace and public.member_is_somebody(m))
    else false end
$function$
