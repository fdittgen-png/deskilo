CREATE OR REPLACE FUNCTION public.request_invoice_void_v1(p_invoice_id uuid, p_request_id uuid, p_reason text DEFAULT ''::text)
 RETURNS jsonb
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select public.financial_subject_command_v1('invoice_void', p_invoice_id, p_request_id, p_reason);
$function$
