CREATE OR REPLACE FUNCTION public.vies_vat_parts(p_vat_id text, p_country text)
 RETURNS jsonb
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
declare
  v text := upper(regexp_replace(coalesce(p_vat_id, ''), '[^A-Za-z0-9]', '', 'g'));
  v_prefix text;
begin
  if v ~ '^[A-Z]{2}' then
    v_prefix := left(v, 2);
    v := substr(v, 3);
  else
    v_prefix := public.eu_country_code(p_country);
  end if;
  if v_prefix = 'GR' then v_prefix := 'EL'; end if;
  return jsonb_build_object('country', v_prefix, 'number', v);
end;
$function$
