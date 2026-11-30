CREATE OR REPLACE FUNCTION public.stock_config_uuid(p_obj jsonb, p_key text, p_field text)
 RETURNS uuid
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
begin
  if not (p_obj ? p_key) or p_obj -> p_key = 'null'::jsonb or p_obj ->> p_key = '' then return null; end if;
  return (p_obj ->> p_key)::uuid;
exception when others then
  perform public.stock_config_refuse(p_field, 'malformed');
  return null;
end;
$function$
