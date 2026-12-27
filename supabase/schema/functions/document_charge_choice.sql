-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.document_charge_choice(p_code charge_codes)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select case when p_code.vat_mode = 'own_rate' then jsonb_build_object('with', p_code.vat_with) else '{}'::jsonb end
$function$
