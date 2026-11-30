CREATE OR REPLACE FUNCTION public.einvoice_document_accepted(p_phase text, p_verdict jsonb)
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select coalesce(p_phase = 'accepted', false)
     and coalesce(p_verdict ->> 'status', '') = 'accepted'
     and coalesce(p_verdict ->> 'document', '') <> 'rejected'
$function$
