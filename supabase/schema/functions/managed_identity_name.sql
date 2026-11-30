CREATE OR REPLACE FUNCTION public.managed_identity_name(p jsonb)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select coalesce(
    nullif(btrim(coalesce(p->>'company', '')), ''),
    nullif(case
      when btrim(coalesce(p->>'first_name','')) = ''
        then upper(btrim(coalesce(p->>'last_name','')))
      when btrim(coalesce(p->>'last_name','')) = ''
        then btrim(coalesce(p->>'first_name',''))
      else btrim(coalesce(p->>'first_name','')) || ' ' ||
           upper(btrim(coalesce(p->>'last_name','')))
    end, ''),
    '');
$function$
