-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.billing_customer_ok(p_workspace uuid, p_subject uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (select 1 from public.members m
                  where m.id = p_subject and m.workspace_id = p_workspace and not m.is_kiosk and m.joined_into is null
                    and (m.status in ('active', 'paused', 'customer') or public.former_member_is_customer(m)
                         -- who left and asks to come back is the customer they were until it is decided
                         or (m.status = 'pending' and public.member_left_on(m.id) is not null and not public.member_erased(m.id)
                             and exists (select 1 from public.billing_parties b
                                          where b.member_id = m.id and b.workspace_id = m.workspace_id and b.archived_at is null))));
$function$
