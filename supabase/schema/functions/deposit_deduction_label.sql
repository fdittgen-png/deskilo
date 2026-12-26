-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.deposit_deduction_label(p_number text, p_lang text, p_arrhes boolean)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
  select coalesce(
           case when p_arrhes
                then '{"fr": "Moins facture d''arrhes n° ", "de": "Abzüglich Arrhes-Rechnung Nr. ",
                       "es": "Menos factura de arras n.º ", "it": "Meno fattura di caparra n. "}'::jsonb
                else '{"fr": "Moins facture d''acompte n° ", "de": "Abzüglich Anzahlungsrechnung Nr. ",
                       "es": "Menos factura de anticipo n.º ", "it": "Meno fattura di acconto n. "}'::jsonb end
             ->> lower(left(coalesce(btrim(p_lang), 'en'), 2)),
           case when p_arrhes then 'Less arrhes invoice no. ' else 'Less deposit invoice no. ' end)
         || p_number
$function$
