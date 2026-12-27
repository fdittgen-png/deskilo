-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.may_view_member_finances(p_member_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (
    select 1 from public.members m
     where m.id = p_member_id
       and (m.user_id = auth.uid()
            or (m.joined_into is not null and exists (select 1 from public.members k
                                                       where k.id = public.member_record_kept(m.id) and k.user_id = auth.uid()))
            or public.has_permission(m.workspace_id, 'viewFinances')
            or public.has_permission(m.workspace_id, 'issueInvoices')
            or (auth.uid() is null and current_setting('deskilo.billing_run', true) = m.workspace_id::text))
  );
$function$
