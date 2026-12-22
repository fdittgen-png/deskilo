-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.national_channel_issuer(p_vat_id text, p_legal_id text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select jsonb_build_array(upper(regexp_replace(coalesce(p_vat_id, ''), '[[:space:].-]', '', 'g')),
                           upper(regexp_replace(coalesce(p_legal_id, ''), '[[:space:].-]', '', 'g')))::text
$function$
