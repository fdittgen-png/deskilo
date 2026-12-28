-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.supplier_compared(p jsonb)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object(
    'name', btrim(coalesce(p ->> 'name', '')),
    -- as supplier_tax_identifier writes a number; one it does not know is compared the same way
    'tax_id_entered', upper(regexp_replace(coalesce(p ->> 'tax_id_entered', ''), '[ .\-]', '', 'g')),
    'tax_id_kind', coalesce(nullif(p ->> 'tax_id_kind', ''), 'vat'),
    'street', btrim(coalesce(p ->> 'street', '')),
    'postal_code', btrim(coalesce(p ->> 'postal_code', '')),
    'city', btrim(coalesce(p ->> 'city', '')),
    'country_code', upper(btrim(coalesce(p ->> 'country_code', ''))),
    'subdivision', public.subdivision_code(p ->> 'subdivision'),
    'contact', btrim(coalesce(p ->> 'contact', '')),
    'supplier_number', btrim(coalesce(p ->> 'supplier_number', '')),
    'order_currency', nullif(upper(btrim(coalesce(p ->> 'order_currency', ''))), ''),
    'payment_term_days', nullif(btrim(p ->> 'payment_term_days'), '')::int,
    'order_lead_days', nullif(btrim(p ->> 'order_lead_days'), '')::int,
    'payment_term_profile_id', nullif(p ->> 'payment_term_profile_id', '')::uuid);
$function$
