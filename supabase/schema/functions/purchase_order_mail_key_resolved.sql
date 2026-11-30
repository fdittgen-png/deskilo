CREATE OR REPLACE FUNCTION public.purchase_order_mail_key_resolved(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select public.business_mail_key_resolved(p_workspace_id)
$function$
