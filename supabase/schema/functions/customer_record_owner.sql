-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.customer_record_owner(p_workspace_id uuid, p_subject uuid)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select case
    when public.billing_party_buyer(p_workspace_id, p_subject) is not null then 'billing'
    -- a record that was erased is nobody's to fill in
    when public.member_profile_closed(p_subject) then 'person'
    when exists (select 1 from public.members m join public.profiles p on p.id = m.user_id
                  where m.id = p_subject and m.workspace_id = p_workspace_id) then 'person'
    when exists (select 1 from public.managed_identities i where i.member_id = p_subject and i.workspace_id = p_workspace_id) then 'identity'
    else 'person' end;
$function$
