-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_bookable(p_workspace_id uuid, p_member_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (select 1 from public.members m
                   left join public.billing_parties b on b.member_id = m.id
                  where m.workspace_id = p_workspace_id and m.id = p_member_id and m.joined_into is null
                    and (m.status = 'active'
                         or (m.status = 'customer' and not m.one_time and b.member_id is not null and b.archived_at is null
                             and btrim(b.first_name || b.last_name) <> '')));
$function$
