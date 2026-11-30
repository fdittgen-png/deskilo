-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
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
