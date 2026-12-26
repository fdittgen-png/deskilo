-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.class_guest_of(p_workspace uuid, p_account uuid)
 RETURNS uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select m.id
    from public.class_guest_records(p_account) r(id) join public.members m on m.id = r.id
   where m.workspace_id = p_workspace and m.user_id is null
     and ((m.status = 'exited' and m.managed_by is null) or m.status = 'customer'
          or (public.customer_record_kept(m)
              and exists (select 1 from public.billing_access_grants g
                           where g.workspace_id = m.workspace_id and g.financial_subject_id = m.id
                             and g.principal_user_id = p_account and g.revoked_at is null)))
$function$
