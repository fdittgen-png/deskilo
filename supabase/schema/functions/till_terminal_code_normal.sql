CREATE OR REPLACE FUNCTION public.till_terminal_code_normal(p_code text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
  select case when v ~ '^[0-9A-HJKMNP-TV-Z]{12}$' then v end
    from (select translate(upper(regexp_replace(coalesce(p_code, ''), '[\s-]', '', 'g')), 'OIL', '011') as v) t;
$function$
