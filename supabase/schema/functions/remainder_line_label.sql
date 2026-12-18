-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.remainder_line_label(p_service text, p_number text, p_lang text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
  select format(coalesce('{"fr": "Solde : %s (acompte facturé n° %s)", "de": "Restbetrag: %s (Anzahlungsrechnung Nr. %s)",
                           "es": "Saldo: %s (factura de anticipo n.º %s)", "it": "Saldo: %s (fattura di acconto n. %s)"}'::jsonb
                  ->> lower(left(coalesce(btrim(p_lang), 'en'), 2)), 'Balance: %s (deposit invoice no. %s)'),
                btrim(coalesce(p_service, '')), btrim(coalesce(p_number, '')))
$function$
