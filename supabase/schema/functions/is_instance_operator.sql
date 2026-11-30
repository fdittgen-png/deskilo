CREATE OR REPLACE FUNCTION public.is_instance_operator()
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select auth.uid() is not null
     and not public.mcp_is_delegated()
     and (exists (select 1 from public.platform_admins where user_id = auth.uid())
          or exists (select 1 from public.instance_delegates
                      where user_id = auth.uid() and status = 'active'));
$function$
