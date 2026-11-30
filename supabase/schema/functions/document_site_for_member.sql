-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.document_site_for_member(p_member_id uuid)
 RETURNS sites
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(
    (select s from public.sites s
       join public.members m on m.home_site_id = s.id
      where m.id = p_member_id and public.is_member_of(m.workspace_id)),
    (select public.default_site(m.workspace_id) from public.members m
      where m.id = p_member_id and public.is_member_of(m.workspace_id)));
$function$
