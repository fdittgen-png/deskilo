CREATE OR REPLACE FUNCTION public.stock_tag_normalize(p_code text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select case when c ~ '^[0-9A-F]{8,20}$' or c ~ '^[0-9A-F]{24,128}$' then c end
    from (select upper(regexp_replace(coalesce(p_code, ''), '[\s:-]', '', 'g')) c) x;
$function$
