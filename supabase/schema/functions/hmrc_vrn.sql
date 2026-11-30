CREATE OR REPLACE FUNCTION public.hmrc_vrn(p_vat_id text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select case when d ~ '^[0-9]{9}$' then d end
    from (select regexp_replace(regexp_replace(upper(coalesce(p_vat_id, '')), '^(GB|XI)', ''), '[^0-9]', '', 'g') as d) x;
$function$
