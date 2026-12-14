-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.indemnity_line_label(p_service text, p_lang text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
  select coalesce('{"fr": "Indemnité d''annulation : ", "de": "Stornoentschädigung: ", "es": "Indemnización por cancelación: ",
                    "it": "Indennizzo di cancellazione: "}'::jsonb
                    ->> lower(left(coalesce(btrim(p_lang), 'en'), 2)), 'Cancellation indemnity: ') || btrim(coalesce(p_service, ''))
$function$
