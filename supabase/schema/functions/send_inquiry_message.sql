CREATE OR REPLACE FUNCTION public.send_inquiry_message(p_inquiry uuid, p_body text)
 RETURNS uuid
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select public.send_inquiry_message_v1(p_inquiry, p_body, null)
$function$
