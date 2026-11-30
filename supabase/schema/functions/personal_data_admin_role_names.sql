CREATE OR REPLACE FUNCTION public.personal_data_admin_role_names()
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
  select jsonb_build_object(
    'en', 'Personal Data Admin',
    'fr', 'Administrateur des données personnelles',
    'de', 'Verantwortliche/r für personenbezogene Daten',
    'es', 'Administrador de datos personales',
    'it', 'Amministratore dei dati personali');
$function$
