CREATE OR REPLACE FUNCTION public.managed_identity_public(p jsonb)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select coalesce((
    select jsonb_object_agg(key, value)
      from jsonb_each_text(coalesce(p, '{}'::jsonb))
     where key in ('courtesy','first_name','last_name','company','country_code')
       and btrim(value) <> ''), '{}'::jsonb);
$function$
