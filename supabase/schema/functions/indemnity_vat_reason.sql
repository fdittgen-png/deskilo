-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.indemnity_vat_reason(p_lang text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
  select coalesce('{"fr": "Hors champ d''application de la TVA", "de": "Nicht steuerbar (außerhalb des Anwendungsbereichs der Umsatzsteuer)",
                    "es": "No sujeto al IVA", "it": "Fuori campo IVA"}'::jsonb
                    ->> lower(left(coalesce(btrim(p_lang), 'en'), 2)), 'Outside the scope of VAT')
$function$
