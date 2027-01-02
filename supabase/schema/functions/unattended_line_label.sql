-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.unattended_line_label(p_service text, p_late boolean, p_lang text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
  select format(coalesce(
           case when p_late
                then '{"fr": "Annulation tardive : %s", "de": "Späte Absage: %s", "es": "Cancelación tardía: %s",
                       "it": "Cancellazione tardiva: %s"}'::jsonb
                else '{"fr": "Rendez-vous manqué : %s", "de": "Versäumter Termin: %s", "es": "Cita perdida: %s",
                       "it": "Appuntamento mancato: %s"}'::jsonb
           end ->> lower(left(coalesce(btrim(p_lang), 'en'), 2)),
           case when p_late then 'Late cancellation: %s' else 'Missed appointment: %s' end),
         btrim(coalesce(p_service, '')))
$function$
