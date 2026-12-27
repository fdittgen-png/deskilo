-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.member_status_days(p_member_id uuid)
 RETURNS TABLE(day date, from_status text, to_status text, at timestamp with time zone, seq bigint)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select c.due_on, c.from_status, c.to_status, c.released_at, c.seq
    from public.member_term_changes c
   where c.member_id = p_member_id and c.kind = 'status' and c.state = 'applied'
  union all
  select public.business_day(d.workspace_id, d.disposed_at), 'active', 'exited', d.disposed_at, 0
    from public.client_record_disposals d
    join public.members m on m.id = d.member_id and m.joined_into is null
   where d.member_id = p_member_id and d.record_id is null and d.cause = 'membership_erasure'
     and coalesce((select c.to_status from public.member_term_changes c
                    where c.member_id = d.member_id and c.kind = 'status' and c.state = 'applied'
                      and c.created_datetime <= d.disposed_at
                    order by c.created_datetime desc, c.seq desc limit 1), 'active') in ('active', 'paused')
$function$
