CREATE OR REPLACE FUNCTION public.einvoice_test_pending(p_phase text, p_verdict jsonb)
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select p_phase in ('prepared', 'sent', 'uncertain')
      or (p_phase = 'accepted'
          and coalesce(p_verdict ->> 'status', '') not in ('accepted', 'rejected')
          and coalesce(p_verdict ->> 'document', '') <> 'rejected')
$function$
