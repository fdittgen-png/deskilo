-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.verifactu_huella_anulacion(p_issuer_nif text, p_number text, p_issue_date text, p_previous_huella text, p_generated_at text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select upper(encode(sha256(convert_to(
    'IDEmisorFacturaAnulada=' || btrim(p_issuer_nif)
    || '&NumSerieFacturaAnulada=' || btrim(p_number)
    || '&FechaExpedicionFacturaAnulada=' || btrim(p_issue_date)
    || '&Huella=' || btrim(p_previous_huella)
    || '&FechaHoraHusoGenRegistro=' || btrim(p_generated_at),
    'UTF8')), 'hex'))
$function$
