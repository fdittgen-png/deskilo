-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.remainder_line_label(p_service text, p_number text, p_lang text, p_arrhes boolean DEFAULT false)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
  select format(coalesce(
           case when p_arrhes
                then '{"fr": "Solde : %s (arrhes facturées n° %s)", "de": "Restbetrag: %s (Arrhes-Rechnung Nr. %s)",
                       "es": "Saldo: %s (factura de arras n.º %s)", "it": "Saldo: %s (fattura di caparra n. %s)"}'::jsonb
                else '{"fr": "Solde : %s (acompte facturé n° %s)", "de": "Restbetrag: %s (Anzahlungsrechnung Nr. %s)",
                       "es": "Saldo: %s (factura de anticipo n.º %s)", "it": "Saldo: %s (fattura di acconto n. %s)"}'::jsonb
           end ->> lower(left(coalesce(btrim(p_lang), 'en'), 2)),
           case when p_arrhes then 'Balance: %s (arrhes invoice no. %s)' else 'Balance: %s (deposit invoice no. %s)' end),
         btrim(coalesce(p_service, '')), btrim(coalesce(p_number, '')))
$function$
