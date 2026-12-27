-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.former_member_is_customer(p_member members)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select p_member.status = 'exited' and not p_member.is_kiosk
     and exists (select 1 from public.billing_parties b
                  where b.member_id = p_member.id and b.workspace_id = p_member.workspace_id and b.archived_at is null)
     and not public.member_erased(p_member.id)
$function$
