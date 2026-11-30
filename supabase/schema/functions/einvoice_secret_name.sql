CREATE OR REPLACE FUNCTION public.einvoice_secret_name(p_workspace_id uuid, p_key text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select 'einvoice:' || p_workspace_id::text || ':' || p_key;
$function$
