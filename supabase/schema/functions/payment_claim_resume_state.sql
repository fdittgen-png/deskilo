CREATE OR REPLACE FUNCTION public.payment_claim_resume_state(p_intent payment_intents)
 RETURNS text
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  select case when public.payment_claim_charge_state(p_intent) = 'ready' and p_intent.request_id is null
              then 'unavailable'
              else public.payment_claim_charge_state(p_intent) end;
$function$
