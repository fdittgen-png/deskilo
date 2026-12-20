-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.deposit_document_label(p_service text, p_lang text, p_arrhes boolean)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
  select coalesce(
           case when p_arrhes
                then '{"fr": "Arrhes : ", "de": "Anzahlung (Arrhes): ", "es": "Arras: ", "it": "Caparra: "}'::jsonb
                else '{"fr": "Acompte : ", "de": "Anzahlung: ", "es": "Anticipo: ", "it": "Acconto: "}'::jsonb end
             ->> lower(left(coalesce(btrim(p_lang), 'en'), 2)),
           case when p_arrhes then 'Deposit (arrhes): ' else 'Deposit: ' end)
         || btrim(coalesce(p_service, ''))
$function$
