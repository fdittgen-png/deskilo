CREATE OR REPLACE FUNCTION public.service_fulfilment_line_scope(p_line jsonb)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object(
    'description', coalesce(p_line ->> 'label', ''),
    'quantity', coalesce(p_line #>> '{commercial,quantity}', ''),
    'unit', coalesce(nullif(p_line #>> '{commercial,unit,label}', ''), p_line #>> '{commercial,unit,code}', ''));
$function$
