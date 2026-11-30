CREATE OR REPLACE FUNCTION public.my_active_member(p_workspace_id uuid)
 RETURNS members
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_member public.members;
begin
  select * into v_member from public.members
   where workspace_id = p_workspace_id
     and user_id = auth.uid()
     and status = 'active';
  if v_member.id is null then
    raise exception 'not a member of this workspace' using errcode = 'DKK28';
  end if;
  return v_member;
end;
$function$
