-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.plan_media_orphans(p_workspace_id uuid, p_limit integer DEFAULT 100)
 RETURNS SETOF text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select o.name from storage.objects o
   where (public.is_owner_of(p_workspace_id)
          or public.has_permission(p_workspace_id, 'manageSites'))
     and o.bucket_id = 'floor-plans'
     and o.name ~ ('^' || p_workspace_id::text
                   || '/(img/[0-9a-f-]{36}|[0-9a-f-]{36}(\.[0-9a-f-]{36})?)$')
     and o.created_at < now() - interval '1 day'
     and not exists (select 1 from public.plan_images i
                      where i.workspace_id = p_workspace_id and i.storage_path = o.name)
     and not exists (select 1 from public.levels l
                      where l.workspace_id = p_workspace_id and l.background_path = o.name)
   order by o.created_at, o.name
   limit least(greatest(coalesce(p_limit, 100), 0), 100);
$function$
