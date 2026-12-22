-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_room_hire_customer_ok(p_workspace_id uuid, p_member_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select public.billing_customer_ok(p_workspace_id, p_member_id)
     and not exists (select 1 from public.billing_parties b where b.member_id = p_member_id and b.archived_at is not null)
$function$
