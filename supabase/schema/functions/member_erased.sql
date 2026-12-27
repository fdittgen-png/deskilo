-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.member_erased(p_member uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (
    select 1 from public.client_record_disposals d
     where d.member_id = p_member and d.record_id is null and d.cause = 'membership_erasure'
       and not exists (select 1 from public.member_term_changes c
                        where c.member_id = d.member_id and c.kind = 'status' and c.state = 'applied'
                          and c.to_status = 'exited' and c.from_status in ('active', 'paused')
                          and c.created_datetime > d.disposed_at))
$function$
