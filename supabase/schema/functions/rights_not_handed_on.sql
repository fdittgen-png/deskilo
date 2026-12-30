-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.rights_not_handed_on(p_giver uuid, p_added text[])
 RETURNS text[]
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(array_agg(a.perm order by a.perm collate "C"), '{}'::text[])
    from (select distinct unnest(p_added) as perm) a
   where not exists (select 1 from public.members g
                      where g.id = p_giver and g.status = 'active'
                        and (g.is_owner or g.co_owner = 'active'
                             or (a.perm <> 'manageRoles' and public.member_has_permission(g.id, a.perm))));
$function$
