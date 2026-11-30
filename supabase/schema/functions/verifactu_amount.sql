CREATE OR REPLACE FUNCTION public.verifactu_amount(p_cents bigint)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select case when p_cents < 0 then '-' else '' end
      || (abs(p_cents) / 100)::text || '.' || lpad((abs(p_cents) % 100)::text, 2, '0')
$function$
