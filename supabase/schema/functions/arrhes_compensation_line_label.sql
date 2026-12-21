-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.arrhes_compensation_line_label(p_service text, p_lang text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
  select coalesce('{"fr": "Indemnité d''annulation par le prestataire (arrhes) : ",
                    "de": "Entschädigung für die Absage durch den Anbieter (Arrhes): ",
                    "es": "Indemnización por cancelación del prestador (arras): ",
                    "it": "Indennizzo per annullamento del prestatore (caparra): "}'::jsonb
                    ->> lower(left(coalesce(btrim(p_lang), 'en'), 2)), 'Compensation for a cancellation by the business (arrhes): ')
         || btrim(coalesce(p_service, ''))
$function$
