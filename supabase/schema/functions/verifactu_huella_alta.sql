-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.verifactu_huella_alta(p_issuer_nif text, p_number text, p_issue_date text, p_type text, p_tax_total text, p_grand_total text, p_previous_huella text, p_generated_at text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select upper(encode(sha256(convert_to(
    'IDEmisorFactura=' || btrim(p_issuer_nif)
    || '&NumSerieFactura=' || btrim(p_number)
    || '&FechaExpedicionFactura=' || btrim(p_issue_date)
    || '&TipoFactura=' || btrim(p_type)
    || '&CuotaTotal=' || btrim(p_tax_total)
    || '&ImporteTotal=' || btrim(p_grand_total)
    || '&Huella=' || btrim(p_previous_huella)
    || '&FechaHoraHusoGenRegistro=' || btrim(p_generated_at),
    'UTF8')), 'hex'))
$function$
