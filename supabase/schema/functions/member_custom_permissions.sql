CREATE OR REPLACE FUNCTION public.member_custom_permissions(p_member_id uuid)
 RETURNS text[]
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(array_agg(distinct p), '{}'::text[])
    from public.workspace_role_members rm
    join public.workspace_roles r on r.id = rm.role_id and r.active
                                 and not r.builtin
    cross join unnest(r.permissions) p
   where rm.member_id = p_member_id;
$function$
