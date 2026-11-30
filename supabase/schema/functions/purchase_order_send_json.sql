CREATE OR REPLACE FUNCTION public.purchase_order_send_json(p_send uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object('id', s.id, 'order_id', s.order_id, 'state', s.state,
    'recipient', s.recipient, 'provider_id', s.provider_id, 'reason', s.reason,
    'created_at', s.created_datetime, 'finished_at', s.finished_at)
    from public.purchase_order_sends s where s.id = p_send;
$function$
