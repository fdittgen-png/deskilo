CREATE OR REPLACE FUNCTION public.leave_workspace(p_workspace_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if auth.uid() is null then raise exception 'not authenticated'; end if;
  update public.members set status = 'exited'
  where workspace_id = p_workspace_id and user_id = auth.uid();
end;
$function$
