CREATE OR REPLACE FUNCTION public.inquiry_request_digest(p_kind text, p_target uuid, p_body text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select encode(sha256(convert_to(jsonb_build_object(
    'kind', p_kind, 'target', p_target, 'body', btrim(coalesce(p_body, '')))::text, 'UTF8')), 'hex')
$function$
