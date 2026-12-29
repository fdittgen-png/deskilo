-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_move_records(p_member uuid)
 RETURNS uuid[]
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with recursive rooms as (
    select w.id from public.members m join public.workspaces x on x.id = m.workspace_id
      join public.workspaces w on w.id = x.id or w.pair_id = x.pair_id where m.id = p_member),
  led(move_id, old_user_id, id, joined_into, step) as (
    select p.move_id, p.old_user_id, m.id, m.joined_into, 0
      from public.moved_people p join public.members m on m.id = p.member_id and m.workspace_id = p.workspace_id where p.workspace_id in (select id from rooms)
    union all
    select l.move_id, l.old_user_id, m.id, m.joined_into, l.step + 1
      from led l join public.members m on m.id = l.joined_into and m.workspace_id in (select id from rooms) where l.step < 20),
  ids as (select distinct l.move_id, l.old_user_id, l.id from led l where l.joined_into is null),
  together(id) as (
    select i.id from ids i where i.id = p_member
    union
    select b.id from together t join ids a on a.id = t.id join ids b on b.move_id = a.move_id and b.old_user_id = a.old_user_id)
  select coalesce(array_agg(t.id order by t.id), '{}') from together t
$function$
