-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_move_person_more(p_member uuid, p_how text)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object(
    'rights', exists (select 1 from public.members m where m.id = any (r.ids) and (m.is_admin or m.co_owner <> 'none')),
    'code_until', case when p_how = 'waiting' then (select max(c.good_until) from public.business_move_owner_codes c
                                                     where c.member_id = any (r.ids) and c.used_at is null and c.ended_at is null and c.good_until > now()) end,
    'other_at', case when p_how = 'without_code' then (select max(l.other_at) from public.business_move_lines(r.ids) l) end,
    'undo_until', (select max(b.came_at) + make_interval(days => 30) from public.business_move_before b join public.members m on m.id = b.member_id and m.user_id = b.user_id
                    where b.member_id = any (r.ids) and b.came_at > now() - make_interval(days => 30) and not m.is_owner and m.user_id <> auth.uid()))
    from (select public.business_move_records(p_member) as ids) r
$function$
