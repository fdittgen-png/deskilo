CREATE OR REPLACE FUNCTION public.organisation_owner_check(p_workspace_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if auth.uid() is null or not public.organisation_owns(p_workspace_id) then
    raise exception 'only an owner of this business may do this' using errcode = '42501';
  end if;
end;
$function$
