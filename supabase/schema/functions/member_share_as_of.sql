-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.member_share_as_of(p_member_id uuid, p_day date, p_current integer)
 RETURNS integer
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(
    (select c.to_pct from public.member_term_changes c
      where c.member_id = p_member_id and c.kind = 'share'
        and c.state in ('applied', 'scheduled') and c.due_on <= p_day
      order by c.due_on desc, c.released_at desc, c.seq desc limit 1),
    (select c.from_pct from public.member_term_changes c
      where c.member_id = p_member_id and c.kind = 'share' and c.state = 'applied'
        and c.due_on > p_day
      order by c.due_on, c.released_at, c.seq limit 1),
    p_current)
$function$
