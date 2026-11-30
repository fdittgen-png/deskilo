CREATE OR REPLACE FUNCTION public.save_purchase_order_mail_settings_v1(p_workspace_id uuid, p_sender_email text, p_sender_name text, p_api_key text, p_revision integer)
 RETURNS jsonb
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select public.save_business_mail_sender_v1(p_workspace_id, p_sender_email, p_sender_name, p_api_key, p_revision)
$function$
