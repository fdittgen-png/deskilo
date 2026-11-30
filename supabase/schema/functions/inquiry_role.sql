CREATE OR REPLACE FUNCTION public.inquiry_role(p_inquiry uuid)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select case
    when i.requester_user_id = auth.uid() then 'requester'
    when public.inquiry_host(i.workspace_id, auth.uid()) then 'host'
  end
  from public.space_inquiries i where i.id = p_inquiry;
$function$
