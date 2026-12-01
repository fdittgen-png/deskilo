-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.master_reference_known(p_kind text, p_value text)
 RETURNS boolean
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  select case p_kind
    when 'country' then exists (select 1 from public.tax_reference t where t.domain = 'country' and t.country = upper(p_value))
    when 'postal_country' then exists (select 1 from public.tax_reference t where t.domain = 'postal_country' and t.country = upper(p_value))
    when 'currency' then exists (select 1 from public.currency_reference c where c.code = p_value)
    when 'language' then public.document_language_supported(p_value)
    else false
  end
$function$
