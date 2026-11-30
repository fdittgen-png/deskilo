CREATE OR REPLACE FUNCTION public.may_validate_by(p_member_id uuid, p_workspace_id uuid, p_type text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (select 1 from public.members m
                  where m.id = p_member_id and m.workspace_id = p_workspace_id)
     and p_type in (select public.member_validator_types(p_member_id));
$function$
