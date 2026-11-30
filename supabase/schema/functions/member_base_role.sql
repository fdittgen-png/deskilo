CREATE OR REPLACE FUNCTION public.member_base_role(p_member uuid)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select case
           when m.is_owner then 'owner'
           when m.co_owner = 'active' then 'co_owner'
           when m.is_admin then 'admin'
           else 'user' end
    from public.members m
   where m.id = p_member
     and (public.is_member_of(m.workspace_id) or m.user_id = auth.uid());
$function$
