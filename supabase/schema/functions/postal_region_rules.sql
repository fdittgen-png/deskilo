CREATE OR REPLACE FUNCTION public.postal_region_rules()
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select '{"CA":{"form":true,"invoice":"seller"},"CH":{"form":false,"invoice":"none"},"ES":{"form":false,"invoice":"none"},"IE":{"form":false,"invoice":"none"},"IT":{"form":true,"invoice":"everyParty"},"RO":{"form":true,"invoice":"everyParty"},"US":{"form":true,"invoice":"seller"}}'::jsonb
$function$
