CREATE OR REPLACE FUNCTION public.bi_views_gate(p_workspace_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if auth.uid() is null or public.mcp_is_delegated()
     or not public.has_permission(p_workspace_id, 'viewAnalytics') then
    raise exception 'only someone who reads this workspace''s analytics keeps views of them'
      using errcode = '42501';
  end if;
end;
$function$
