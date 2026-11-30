CREATE OR REPLACE FUNCTION public.organisation_house_fenced_amounts()
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select '{"services": ["price_cents", "default_sale_price_cents"],
           "packages": ["price_cents"],
           "validation_policies": ["min_amount_cents"],
           "closure_days": []}'::jsonb
$function$
