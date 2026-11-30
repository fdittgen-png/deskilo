CREATE OR REPLACE FUNCTION public.request_refund_v1(p_invoice_id uuid, p_request_id uuid, p_note text DEFAULT ''::text)
 RETURNS jsonb
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select public.financial_subject_command_v1('refund', p_invoice_id, p_request_id, p_note);
$function$
