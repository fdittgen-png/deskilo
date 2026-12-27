-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.charge_code_json(c charge_codes)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object('id', c.id, 'code', c.code, 'label', c.label, 'vat_mode', c.vat_mode, 'vat_rate_id', c.vat_rate_id, 'vat_with', c.vat_with,
                            'auto', c.auto, 'amount_minor', c.amount_minor, 'free_from_minor', c.free_from_minor,
                            'active', c.active, 'revision', c.revision);
$function$
