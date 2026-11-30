CREATE OR REPLACE FUNCTION public.service_fulfilment_invoice_ids(f service_fulfilments)
 RETURNS SETOF uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select c.invoice_id from public.customer_quote_conversions c
   where f.source_kind = 'quote' and c.quote_id = f.source_id
  union
  select f.source_id where f.source_kind = 'invoice'
  union
  select k.invoice_id from public.service_fulfilment_invoice_links k where k.fulfilment_id = f.id;
$function$
