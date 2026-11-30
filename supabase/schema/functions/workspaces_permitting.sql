CREATE OR REPLACE FUNCTION public.workspaces_permitting(p_perms text[])
 RETURNS SETOF uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select m.workspace_id
    from public.members m
   where m.user_id = auth.uid() and m.status = 'active'
     and exists (select 1 from unnest(p_perms) as p(perm)
                  where public.has_permission(m.workspace_id, p.perm));
$function$
