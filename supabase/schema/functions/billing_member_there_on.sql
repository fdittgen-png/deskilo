-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.billing_member_there_on(p_member_id uuid, p_day date)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (select 1 from public.members m join public.workspaces w on w.id = m.workspace_id
                  where m.id = p_member_id
                    and (m.joined_at at time zone coalesce(nullif(w.timezone, ''), 'UTC'))::date <= p_day)
     and not exists (select 1 from public.member_term_changes c
                      where c.member_id = p_member_id and c.kind = 'status' and c.state = 'applied'
                        and c.from_status in ('pending', 'exited') and c.to_status = 'active' and c.due_on > p_day)
$function$
