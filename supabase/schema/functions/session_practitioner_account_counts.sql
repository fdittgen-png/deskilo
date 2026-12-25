-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_practitioner_account_counts(p_practitioner_id uuid, p_at timestamp with time zone)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (select 1 from public.session_practitioner_accounts a
                   join public.members m on m.workspace_id = a.workspace_id and m.id = a.member_id
                  where a.practitioner_id = p_practitioner_id
                    and (a.linked_at <= p_at or (a.linked_by is not null and a.linked_by is distinct from m.user_id)));
$function$
