-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.service_fulfilment_line_scope(p_line jsonb)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object(
    'description', public.invoice_line_description(p_line),
    'quantity', coalesce(p_line #>> '{commercial,quantity}', ''),
    'unit', coalesce(nullif(p_line #>> '{commercial,unit,label}', ''), p_line #>> '{commercial,unit,code}', ''));
$function$
