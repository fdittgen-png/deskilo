CREATE OR REPLACE FUNCTION public.standalone_invoice_goods_mark(p_line jsonb, p_input jsonb)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select jsonb_set(jsonb_set(jsonb_set(p_line, '{kind}', '"goods"'), '{supply}', '"goods"'), '{commercial,supply}', '"goods"')
         || jsonb_build_object('stock', jsonb_strip_nulls(jsonb_build_object(
              'item_id', p_input ->> 'item_id',
              'variant_id', nullif(p_input ->> 'variant_id', ''),
              'lot_id', nullif(p_input ->> 'lot_id', ''),
              'units', p_input -> 'units')))
$function$
