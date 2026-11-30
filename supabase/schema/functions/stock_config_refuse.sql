-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_config_refuse(p_field text, p_reason text)
 RETURNS void
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
begin
  perform public.refuse('DKG11', jsonb_build_object('field', p_field, 'reason', p_reason),
    format('the stock configuration is not valid: %s (%s)', p_field, p_reason));
end;
$function$
