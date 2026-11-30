-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.account_group_details(p_group uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object(
           'id', g.id, 'title', g.title, 'description', g.description,
           'announce_only', g.announce_only,
           'member_count', (select count(*) from public.account_group_members m
                             where m.group_id = g.id and m.left_at is null),
           'i_am_admin', public.account_group_admin(g.id))
    from public.account_groups g
   where g.id = p_group and public.account_group_member(g.id);
$function$
