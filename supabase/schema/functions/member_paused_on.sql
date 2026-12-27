-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.member_paused_on(p_member_id uuid, p_day date, p_current text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(
    (select c.to_status from public.member_term_changes c
      where c.member_id = p_member_id and c.kind = 'status'
        and c.state in ('applied', 'scheduled') and c.due_on <= p_day
        and not (p_current not in ('active', 'paused') and c.due_on = p_day and c.to_status in ('exited', 'pending'))
      order by c.due_on desc, c.released_at desc, c.seq desc limit 1),
    case when p_day < date_trunc('month', public.workspace_today(
                (select m.workspace_id from public.members m where m.id = p_member_id)))::date
         then 'active' end,
    (select c.from_status from public.member_term_changes c
      where c.member_id = p_member_id and c.kind = 'status' and c.state = 'applied'
        and c.due_on > p_day
      order by c.due_on, c.released_at, c.seq limit 1),
    p_current) = 'paused'
$function$
