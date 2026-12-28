-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.whatsapp_pair_lock(p_a uuid, p_b uuid)
 RETURNS void
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select pg_advisory_xact_lock(hashtextextended('whatsapp_share:' || least(p_a, p_b)::text || greatest(p_a, p_b)::text, 0));
$function$
