CREATE OR REPLACE FUNCTION public.administrator_role_names()
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select '{"en": "Administrator", "fr": "Administrateur·rice",
           "de": "Administrator:in", "es": "Administrador/a",
           "it": "Amministratore"}'::jsonb;
$function$
