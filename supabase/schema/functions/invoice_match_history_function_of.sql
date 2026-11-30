CREATE OR REPLACE FUNCTION public.invoice_match_history_function_of(p_query text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select substring(p_query from '"?public"?\s*\.\s*"?([a-z_0-9]+)"?\s*\(');
$function$
