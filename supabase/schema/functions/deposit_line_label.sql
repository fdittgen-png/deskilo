-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.deposit_line_label(p_service text, p_lang text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
  select case lower(left(coalesce(btrim(p_lang), 'en'), 2))
           when 'fr' then 'Acompte : ' when 'de' then 'Anzahlung: ' when 'es' then 'Anticipo: '
           when 'it' then 'Acconto: ' else 'Deposit: ' end || btrim(coalesce(p_service, ''))
$function$
