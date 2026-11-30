CREATE OR REPLACE FUNCTION public.accounting_idempotency_key(p_identity text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select encode(sha256(convert_to(p_identity, 'UTF8')), 'hex');
$function$
