CREATE OR REPLACE FUNCTION public.purchase_order_mail_secret_name(p_workspace_id uuid)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select 'purchase-order-mail:' || p_workspace_id::text;
$function$
